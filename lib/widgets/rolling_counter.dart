import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/* ══ Rolling counter (ported from Bencho, MIT license) ═════════════════════
   A number between a minus and a plus. Every digit is a strip
   of 0–9 behind a window, and changing the number rolls the
   strips to their new digits like an odometer.

   ── EACH COLUMN COUNTS, IT DOES NOT SHOW ───────────────
   A column's target is not its digit but the number of whole
   tens, hundreds… in the value: 1284 is 1284 for the ones
   column, 128 for the tens, 12 for the hundreds. So 9 → 10 is
   the ones column moving FORWARD one more step (9 → 0) and the
   tens moving forward one — never a strip running back down
   through eight digits to reach zero. The strip is 0–9 and a
   second 0, and where it sits is the count taken round ten.

   ── ONE SPRING PER COLUMN, AND THEY GO IN TURN ─────────
   A change reaches the ones first and each column to the left
   a little later — Stagger — so a carry reads as a carry,
   rippling up the number, rather than the whole row jumping.

   ── THREE WAYS TO CHANGE IT ────────────────────────────
   Press a button for one step; hold it and it repeats, faster
   the longer you hold. Or take the number itself and drag it
   up or down, a step every few pixels. */

/* 0..100 into the two numbers a spring actually has.
   The pair is chosen by DAMPING RATIO and then written back
   as stiffness and decay:
     zeta = -ln(d) / (2 * sqrt(k))
     0   → zeta ~0.85, heavy, arrives without a ring
     50  → zeta ~0.41, balanced elastic settle
     100 → zeta ~0.20, lively, two visible rebounds */
({double k, double d}) _springOf(double tune) => (
      /* stiffness: how hard it is pulled toward the target */
      k: 0.08 + (tune / 100) * 0.16,
      /* decay, per frame: how much of the velocity survives */
      d: 0.62 + (tune / 100) * 0.2,
    );

class _DigitCol {
  _DigitCol(double initial)
      : pos = initial,
        target = initial;

  double pos;
  double vel = 0;
  double target;
  final List<int> dueMs = <int>[];
  final List<double> nextTargets = <double>[];
}

class RollingCounter extends StatefulWidget {
  const RollingCounter({
    super.key,
    required this.value,
    required this.onIncrement,
    required this.onDecrement,
    this.places = 3,
    this.bounce = 45,
    this.staggerMs = 45,
    this.cellHeight = 30,
    this.pad = 3,
    this.corner = 14,
  });

  final int value;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  /// Number of digit columns (3 supports 0..999).
  final int places;

  /// How lively a digit lands, 0..100.
  final double bounce;

  /// Milliseconds between one column moving and the next, 0..120.
  final int staggerMs;

  /// The window a digit is seen through, px.
  final double cellHeight;

  /// The slab's inset round the buttons — outer corner minus pad gives
  /// concentric inner button radii.
  final double pad;

  /// The slab's outer corner radius, px.
  final double corner;

  @override
  State<RollingCounter> createState() => _RollingCounterState();
}

class _RollingCounterState extends State<RollingCounter>
    with SingleTickerProviderStateMixin {
  late final List<_DigitCol> _cols;
  late final Ticker _ticker;
  final ValueNotifier<int> _frameTick = ValueNotifier<int>(0);
  Duration? _lastTick;
  final Stopwatch _clock = Stopwatch()..start();

  Timer? _holdTimer;
  int _holdStartMs = 0;
  double _dragAccum = 0;

  /* a step of vertical drag, px */
  static const double _dragStepPx = 14;

  @override
  void initState() {
    super.initState();
    _cols = List.generate(widget.places, (p) {
      final placeDiv = math.pow(10, p).toInt();
      return _DigitCol((widget.value ~/ placeDiv).toDouble());
    });
    _ticker = createTicker(_onTick);
  }

  @override
  void didUpdateWidget(covariant RollingCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    _scheduleValue(widget.value);
  }

  @override
  void dispose() {
    _stopHold();
    _ticker.dispose();
    _frameTick.dispose();
    _clock.stop();
    super.dispose();
  }

  void _scheduleValue(int v) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final nowMs = _clock.elapsedMilliseconds;
    for (var p = 0; p < _cols.length; p++) {
      final placeDiv = math.pow(10, p).toInt();
      final to = (v ~/ placeDiv).toDouble();
      final col = _cols[p];
      if (reduceMotion) {
        col.pos = col.target = to;
        col.vel = 0;
        col.dueMs.clear();
        col.nextTargets.clear();
      } else {
        col.dueMs.add(nowMs + p * widget.staggerMs);
        col.nextTargets.add(to);
      }
    }
    if (reduceMotion) {
      _frameTick.value++;
    } else if (!_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    /* Frames, not milliseconds. `dt` is expressed in sixtieths of a second
       and the damping is RAISED to it rather than multiplied by it, so a
       dropped frame decays the same amount of energy as the frames it replaced. */
    final dt = _lastTick == null
        ? 1.0
        : ((elapsed - _lastTick!).inMicroseconds / 16667.0).clamp(0.0, 2.5);
    _lastTick = elapsed;

    final spring = _springOf(widget.bounce);
    final nowMs = _clock.elapsedMilliseconds;
    var busy = false;

    for (final c in _cols) {
      while (c.dueMs.isNotEmpty && c.dueMs.first <= nowMs) {
        c.dueMs.removeAt(0);
        c.target = c.nextTargets.removeAt(0);
      }
      if (c.dueMs.isNotEmpty) busy = true;

      /* A column far from home jumps most of the way in whole turns first. */
      final gap = c.target - c.pos;
      if (gap.abs() > 24) {
        c.pos += ((gap - gap.sign * 24) / 10).round() * 10;
      }

      c.vel += (c.target - c.pos) * spring.k * dt;
      c.vel *= math.pow(spring.d, dt).toDouble();
      c.pos += c.vel * dt;

      if ((c.target - c.pos).abs() < 0.004 && c.vel.abs() < 0.004) {
        c.pos = c.target;
        c.vel = 0;
      } else {
        busy = true;
      }
    }

    // Notify only the digit strips to repaint — never rebuild the outer keys/tooltips.
    _frameTick.value++;
    if (!busy && _ticker.isActive) {
      /* The loop parks itself the moment the value has settled. */
      _ticker.stop();
      _lastTick = null;
    }
  }

  void _startHold(int dir) {
    _stopHold();
    _step(dir);
    _holdStartMs = _clock.elapsedMilliseconds;
    void repeat() {
      if (!mounted) return;
      final held = _clock.elapsedMilliseconds - _holdStartMs;
      _step(dir);
      _holdTimer = Timer(
        Duration(milliseconds: held > 900 ? 55 : 90),
        repeat,
      );
    }

    _holdTimer = Timer(const Duration(milliseconds: 380), repeat);
  }

  void _stopHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _step(int dir) {
    if (dir > 0) {
      widget.onIncrement();
    } else {
      widget.onDecrement();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final h = widget.cellHeight + widget.pad * 2;
    final r = widget.corner.clamp(0.0, h / 2);
    final innerR = math.max(0.0, r - widget.pad);
    final shownDigits = math.max(1, widget.value.abs().toString().length);
    final digitStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: widget.cellHeight * 0.54,
          fontWeight: FontWeight.w700,
          color: AppColors.text,
          height: 1.0,
          letterSpacing: -0.3,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

    return Container(
      padding: EdgeInsets.all(widget.pad),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(r),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CounterKey(
            icon: Icons.remove_rounded,
            tooltip: 'Decrease quantity',
            size: widget.cellHeight,
            radius: innerR,
            reduceMotion: reduceMotion,
            onTapDown: () => _startHold(-1),
            onTapEnd: _stopHold,
            onActivate: () => _step(-1),
          ),
          Semantics(
            label: 'Quantity ${widget.value}. Drag up or down to change.',
            value: '${widget.value}',
            increasedValue: '${widget.value + 1}',
            decreasedValue: '${math.max(0, widget.value - 1)}',
            onIncrease: widget.onIncrement,
            onDecrease: widget.onDecrement,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowUp):
                    widget.onIncrement,
                const SingleActivator(LogicalKeyboardKey.arrowDown):
                    widget.onDecrement,
              },
              child: Focus(
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeUpDown,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => _dragAccum = 0,
                    onVerticalDragUpdate: (details) {
                      /* up is more */
                      _dragAccum += -details.delta.dy;
                      while (_dragAccum >= _dragStepPx) {
                        _dragAccum -= _dragStepPx;
                        _step(1);
                      }
                      while (_dragAccum <= -_dragStepPx) {
                        _dragAccum += _dragStepPx;
                        _step(-1);
                      }
                    },
                    onVerticalDragEnd: (_) => _dragAccum = 0,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(
                        height: widget.cellHeight,
                        child: ShaderMask(
                          shaderCallback: (bounds) => const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.0, 0.2, 0.8, 1.0],
                            colors: [
                              Colors.transparent,
                              Colors.black,
                              Colors.black,
                              Colors.transparent,
                            ],
                          ).createShader(bounds),
                          blendMode: BlendMode.dstIn,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < widget.places; i++)
                                _buildColumn(
                                  place: widget.places - 1 - i,
                                  visible: (widget.places - 1 - i) < shownDigits,
                                  style: digitStyle,
                                  reduceMotion: reduceMotion,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          _CounterKey(
            icon: Icons.add_rounded,
            tooltip: 'Increase quantity',
            size: widget.cellHeight,
            radius: innerR,
            reduceMotion: reduceMotion,
            onTapDown: () => _startHold(1),
            onTapEnd: _stopHold,
            onActivate: () => _step(1),
          ),
        ],
      ),
    );
  }

  Widget _buildColumn({
    required int place,
    required bool visible,
    required TextStyle? style,
    required bool reduceMotion,
  }) {
    final col = _cols[place];
    final colWidth = visible ? widget.cellHeight * 0.44 : 0.0;
    final digitStrip = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final d in const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0])
          SizedBox(
            height: widget.cellHeight,
            child: Center(
              child: Text('$d', style: style),
            ),
          ),
      ],
    );

    return RepaintBoundary(
      child: AnimatedContainer(
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
        curve: Curves.easeOutBack,
        width: colWidth,
        height: widget.cellHeight,
        clipBehavior: Clip.hardEdge,
        decoration: const BoxDecoration(),
        child: AnimatedOpacity(
          opacity: visible ? 1.0 : 0.0,
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: widget.cellHeight * 11,
            maxHeight: widget.cellHeight * 11,
            child: AnimatedBuilder(
              animation: _frameTick,
              child: digitStrip,
              builder: (context, child) {
                final modPos = ((col.pos % 10) + 10) % 10;
                return Transform.translate(
                  offset: Offset(0, -modPos * widget.cellHeight),
                  child: child,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CounterKey extends StatefulWidget {
  const _CounterKey({
    required this.icon,
    required this.tooltip,
    required this.size,
    required this.radius,
    required this.reduceMotion,
    required this.onTapDown,
    required this.onTapEnd,
    required this.onActivate,
  });

  final IconData icon;
  final String tooltip;
  final double size;
  final double radius;
  final bool reduceMotion;
  final VoidCallback onTapDown;
  final VoidCallback onTapEnd;
  final VoidCallback onActivate;

  @override
  State<_CounterKey> createState() => _CounterKeyState();
}

class _CounterKeyState extends State<_CounterKey> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scale = widget.reduceMotion ? 1.0 : (_pressed ? 0.90 : 1.0);
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        onTap: widget.onActivate,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) {
            setState(() {
              _hovered = false;
              _pressed = false;
            });
            widget.onTapEnd();
          },
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter):
                  widget.onActivate,
              const SingleActivator(LogicalKeyboardKey.space):
                  widget.onActivate,
            },
            child: Focus(
              onFocusChange: (v) => setState(() => _focused = v),
              child: GestureDetector(
                onTapDown: (_) {
                  setState(() => _pressed = true);
                  widget.onTapDown();
                },
                onTapUp: (_) {
                  setState(() => _pressed = false);
                  widget.onTapEnd();
                },
                onTapCancel: () {
                  setState(() => _pressed = false);
                  widget.onTapEnd();
                },
                child: AnimatedScale(
                  scale: scale,
                  duration: widget.reduceMotion
                      ? Duration.zero
                      : Duration(milliseconds: _pressed ? 110 : 200),
                  curve: Curves.easeOut,
                  child: AnimatedContainer(
                    duration: widget.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: _hovered
                          ? AppColors.text.withValues(alpha: 0.11)
                          : AppColors.text.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(widget.radius),
                      border: _focused
                          ? Border.all(color: AppColors.accentDark, width: 2)
                          : null,
                    ),
                    child: Icon(
                      widget.icon,
                      size: 16,
                      color: AppColors.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

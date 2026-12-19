import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/* ══ Seek (ported from Bencho, MIT license) ═════════════════════════════════
   A search icon that becomes a search field.

   ONE OBJECT, NOT TWO. Everything here follows from that. There is a single
   box whose WIDTH is the state, and the icon and the field are both inside
   it the whole time:

   · The lens never moves relative to the box. It sits at a fixed inset from
     the left edge, and at the closed width that inset happens to centre it —
     (shut - lens) / 2 is both "centred in a circle" and "aligned in a field".

   · Height never changes and the corner is fully round at every width, so
     the SHAPE is one rule rather than a tween with two ends: a circle when
     shut and a pill when open.

   · The press is a real beat: a click compresses the object for 90ms before
     it expands, because a thing that yields before it moves reads as having
     been pushed. */

/* 0..100 into stiffness (k) and per-frame decay (d):
     zeta = -ln(d) / (2 * sqrt(k))
     0   → zeta ~0.85, heavy, arrives without a ring
     50  → zeta ~0.41, balanced elastic settle
     100 → zeta ~0.20, lively, two visible rebounds */
({double k, double d}) _seekSpringOf(double tune) => (
      k: 0.08 + (tune / 100) * 0.16,
      d: 0.62 + (tune / 100) * 0.2,
    );

class SeekSearch extends StatefulWidget {
  const SeekSearch({
    super.key,
    required this.controller,
    required this.onChanged,
    this.placeholder = 'Search treats...',
    this.shutSize = 46,
    this.openWidth = 240,
    this.spring = 25,
    this.give = 45,
    this.alignment = Alignment.center,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final double shutSize;
  final double openWidth;

  /// How the width settles, 0..100 (20–30 gives a crisp control settle).
  final double spring;

  /// How far the shut circle leans toward the pointer, 0..100.
  final double give;

  /// Center alignment grows symmetrically; centerRight fits a top-right AppBar.
  final Alignment alignment;

  @override
  State<SeekSearch> createState() => _SeekSearchState();
}

class _SeekSearchState extends State<SeekSearch>
    with SingleTickerProviderStateMixin {
  final FocusNode _fieldFocus = FocusNode();
  late final Ticker _ticker;
  final ValueNotifier<double> _widthNotifier = ValueNotifier<double>(0);

  Duration? _lastTick;
  double _curWidth = 0;
  double _vel = 0;
  double _targetWidth = 0;

  bool _open = false;
  bool _pressed = false;
  bool _hovered = false;
  bool _busy = false;
  Offset _lean = Offset.zero;

  Timer? _beatTimer;
  Timer? _busyTimer;

  double get _lensSize => (widget.shutSize * 0.42).clamp(18.0, 22.0);
  double get _inset => (widget.shutSize - _lensSize) / 2;

  @override
  void initState() {
    super.initState();
    _open = widget.controller.text.trim().isNotEmpty;
    _curWidth = _open ? widget.openWidth : widget.shutSize;
    _targetWidth = _curWidth;
    _widthNotifier.value = _curWidth;
    _ticker = createTicker(_onTick);
    _fieldFocus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant SeekSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openWidth != oldWidget.openWidth ||
        widget.shutSize != oldWidget.shutSize) {
      _setTargetWidth(_open ? widget.openWidth : widget.shutSize);
    }
  }

  @override
  void dispose() {
    _beatTimer?.cancel();
    _busyTimer?.cancel();
    _fieldFocus.removeListener(_onFocusChange);
    _fieldFocus.dispose();
    _ticker.dispose();
    _widthNotifier.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_fieldFocus.hasFocus && _open && widget.controller.text.trim().isEmpty) {
      _close();
    }
  }

  void _setTargetWidth(double target) {
    _targetWidth = target;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _curWidth = target;
      _vel = 0;
      _widthNotifier.value = _curWidth;
      if (_ticker.isActive) _ticker.stop();
      return;
    }
    if (!_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == null
        ? 1.0
        : ((elapsed - _lastTick!).inMicroseconds / 16667.0).clamp(0.0, 2.5);
    _lastTick = elapsed;

    final spring = _seekSpringOf(widget.spring.clamp(0, 100));
    _vel += (_targetWidth - _curWidth) * spring.k * dt;
    _vel *= math.pow(spring.d, dt).toDouble();
    _curWidth += _vel * dt;

    if ((_targetWidth - _curWidth).abs() < 0.05 && _vel.abs() < 0.05) {
      _curWidth = _targetWidth;
      _vel = 0;
      _widthNotifier.value = _curWidth;
      _ticker.stop();
      _lastTick = null;
      return;
    }
    _widthNotifier.value = _curWidth;
  }

  /* Compress for 90ms, then expand and focus so the caret lands with the field. */
  void _startOpen() {
    if (_open) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _pressed = true;
      _lean = Offset.zero;
    });
    _beatTimer?.cancel();
    _beatTimer = Timer(
      reduceMotion ? Duration.zero : const Duration(milliseconds: 90),
      () {
        if (!mounted) return;
        setState(() {
          _pressed = false;
          _open = true;
        });
        _setTargetWidth(math.max(widget.shutSize, widget.openWidth));
        _fieldFocus.requestFocus();
      },
    );
  }

  void _close({bool clear = false}) {
    if (clear && widget.controller.text.isNotEmpty) {
      widget.controller.clear();
      widget.onChanged('');
    }
    if (!_open) return;
    setState(() {
      _open = false;
      _busy = false;
    });
    _setTargetWidth(widget.shutSize);
    _fieldFocus.unfocus();
  }

  /* The lens acknowledges typing with one short beat per burst, not per key. */
  void _onTyped(String value) {
    widget.onChanged(value);
    if (!_busy) setState(() => _busy = true);
    _busyTimer?.cancel();
    _busyTimer = Timer(const Duration(milliseconds: 340), () {
      if (mounted) setState(() => _busy = false);
    });
  }

  void _onHoverMove(PointerEvent event) {
    if (_open || MediaQuery.disableAnimationsOf(context)) return;
    final half = widget.shutSize / 2;
    final dx = event.localPosition.dx - half;
    final dy = event.localPosition.dy - half;
    final d = math.sqrt(dx * dx + dy * dy);
    const radius = 56.0;
    if (d > radius) {
      if (_lean != Offset.zero) setState(() => _lean = Offset.zero);
      return;
    }
    final pull =
        math.pow(1 - d / radius, 1.4).toDouble() * (1.5 + (widget.give / 100) * 3.5);
    final next = Offset((dx / (d == 0 ? 1 : d)) * pull, (dy / (d == 0 ? 1 : d)) * pull);
    setState(() => _lean = next);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final skinScale = reduceMotion
        ? 1.0
        : (!_open && _pressed)
            ? 0.93
            : (!_open && _hovered)
                ? 1.045
                : 1.0;

    return RepaintBoundary(
      child: Align(
        alignment: widget.alignment,
        widthFactor: 1,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onHover: _onHoverMove,
          onExit: (_) => setState(() {
            _hovered = false;
            _lean = Offset.zero;
          }),
          child: AnimatedScale(
            scale: skinScale,
            duration: reduceMotion
                ? Duration.zero
                : Duration(milliseconds: _pressed ? 140 : 200),
            curve: Curves.easeOut,
            child: AnimatedContainer(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(_lean.dx, _lean.dy, 0),
              child: ValueListenableBuilder<double>(
                valueListenable: _widthNotifier,
                builder: (context, width, _) {
                  final span =
                      math.max(1.0, widget.openWidth - widget.shutSize);
                  final p = ((width - widget.shutSize) / span).clamp(0.0, 1.0);
                  /* Placeholder and caret arrive in the last third once there is room. */
                  final say = ((p - 0.55) / 0.45).clamp(0.0, 1.0);
                  final clampedW =
                      width.clamp(widget.shutSize, widget.openWidth + 24);

                  return Container(
                    width: clampedW,
                    height: widget.shutSize,
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(widget.shutSize / 2),
                      border: Border.all(
                        color: _open || _hovered
                            ? AppColors.accent.withValues(alpha: 0.45)
                            : AppColors.line,
                        width: _open ? 1.5 : 1.0,
                      ),
                      boxShadow: _open ? AppShadows.sm : const [],
                    ),
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        // Fixed left inset: centred in circle when shut, field
                        // padding when open.
                        Positioned(
                          left: _inset,
                          child: IgnorePointer(
                            child: CustomPaint(
                              size: Size.square(_lensSize),
                              painter: _SeekLensPainter(
                                color: _busy
                                    ? AppColors.text
                                    : _open
                                        ? AppColors.muted
                                        : _hovered
                                            ? AppColors.text
                                            : AppColors.accent,
                                strokeWidth: _busy ? 1.85 : 1.5,
                              ),
                            ),
                          ),
                        ),
                        // Input field present from frame 0, revealed by `say`.
                        Positioned(
                          left: _inset + _lensSize + 10,
                          right: 34,
                          top: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            ignoring: !_open,
                            child: Opacity(
                              opacity: say,
                              child: Transform.translate(
                                offset: Offset((1 - say) * -6, 0),
                                child: CallbackShortcuts(
                                  bindings: {
                                    const SingleActivator(
                                      LogicalKeyboardKey.escape,
                                    ): () => _close(clear: true),
                                  },
                                  child: Center(
                                    child: TextField(
                                      controller: widget.controller,
                                      focusNode: _fieldFocus,
                                      onChanged: _onTyped,
                                      textInputAction: TextInputAction.search,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            fontSize: 14.5,
                                            color: AppColors.text,
                                          ),
                                      decoration: InputDecoration(
                                        isDense: true,
                                        filled: false,
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        contentPadding: EdgeInsets.zero,
                                        hintText: widget.placeholder,
                                        hintStyle: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontSize: 14.5,
                                              color: AppColors.muted
                                                  .withValues(alpha: 0.6),
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Clear / collapse button when open.
                        if (_open)
                          Positioned(
                            right: 4,
                            child: Opacity(
                              opacity: say,
                              child: IconButton(
                                tooltip: 'Clear search',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(
                                  width: 32,
                                  height: 32,
                                ),
                                padding: EdgeInsets.zero,
                                onPressed: () => _close(clear: true),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                        // Full-circle hit target while shut.
                        if (!_open)
                          Positioned.fill(
                            child: Tooltip(
                              message: 'Search treats',
                              child: Semantics(
                                button: true,
                                label: 'Search treats',
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      widget.shutSize / 2,
                                    ),
                                    onTap: _startOpen,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom-drawn 18x18 magnifying lens matching Bencho's Seek stroke geometry
/// so the stroke can subtly thicken while typing (1.5 → 1.85).
class _SeekLensPainter extends CustomPainter {
  const _SeekLensPainter({
    required this.color,
    required this.strokeWidth,
  });

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 18.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * scale
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    canvas.drawCircle(
      Offset(7.6 * scale, 7.6 * scale),
      5.4 * scale,
      paint,
    );
    canvas.drawLine(
      Offset(11.6 * scale, 11.6 * scale),
      Offset(15.4 * scale, 15.4 * scale),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _SeekLensPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

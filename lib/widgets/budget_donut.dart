import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../theme/theme.dart';

/// One slice in [BudgetDonut].
class BudgetDonutSlice {
  const BudgetDonutSlice({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;
}

/* ══ Budget donut ═══════════════════════════════════════════
   Native Flutter port of Bencho's BudgetDonut (MIT — bencho.dev/licence).
   A ring of soft slices, one per status/category. Tap one and it comes
   forward, the others step back, and the figure in the middle rolls to
   that slice's value. Tap it again, or the hole, and it settles back.

   ── TWO VIEWS, ONE RING ───────────────────────────────────
   Flat is the ring seen from straight above; 3D is the same ring lying
   on the table with walls under it. `t` is how far it has tipped over,
   and everything in between is drawn, so a change of view is the ring
   itself going over: it leans back, widens and turns once round, and
   its slices rise out of the table one after another. Going back they
   sink first and the ring stands up.

   ── DRAWN, NOT 3D ──────────────────────────────────────────
   Plain 2D Canvas. A point at angle a, radius r and height z sits at
   (r cos, r sin * tilt - z). A wall is the stretch of a slice's outline
   that faces you, pulled down to the table. Walls first, far to near,
   then the tops, and the lifted slice last of all.

   ── SPRINGS ────────────────────────────────────────────────
   Each slice has a lift, a hover, a drop and a rise, all integrated on
   one Ticker that only runs while something is moving. */

class _Spring {
  _Spring(this.x) : to = x;
  double x;
  double v = 0;
  double to;

  bool get settled => (x - to).abs() < 0.001 && v.abs() < 0.001;
}

class _SliceRender {
  const _SliceRender({
    required this.topPath,
    required this.walls,
  });

  final Path topPath;
  final List<_WallRender> walls;
}

class _WallRender {
  const _WallRender({
    required this.path,
    required this.y,
    required this.sliceIndex,
  });

  final Path path;
  final double y;
  final int sliceIndex;
}

class BudgetDonut extends StatefulWidget {
  const BudgetDonut({
    super.key,
    required this.title,
    required this.slices,
    this.centerSubtitle = 'Total orders',
    this.depth = 22,
    this.hole = 64,
    this.initial3D = true,
  });

  final String title;
  final List<BudgetDonutSlice> slices;
  final String centerSubtitle;
  final double depth;
  final double hole;
  final bool initial3D;

  @override
  State<BudgetDonut> createState() => _BudgetDonutState();
}

class _BudgetDonutState extends State<BudgetDonut>
    with SingleTickerProviderStateMixin {
  static const double _plotW = 320;
  static const double _plotH = 204;
  static const double _cx = _plotW / 2;
  static const double _cy = _plotH / 2;

  /* each pair is [Flat, 3D] */
  static const double _bigFlat = 88;
  static const double _big3D = 124;
  static const double _tiltFlat = 1.0;
  static const double _tilt3D = 0.6;
  static const double _roundFlat = 8;
  static const double _round3D = 10;
  static const double _gap = 5;
  static const double _swell = 7; /* Flat: how far a picked slice grows outward */
  static const double _liftOut = 15; /* 3D: how far it moves out along its middle */
  static const double _liftUp = 12; /* and how far up at the back */
  static const double _drop = 40; /* 3D: px the slices fall from on first view */

  late bool _solid;
  int? _sel;
  int? _prevSel;
  int? _hot;
  int? _topSlice;

  late List<_Spring> _lift;
  late List<_Spring> _hov;
  late List<_Spring> _dropSprings;
  late List<_Spring> _rise;
  late _Spring _tip;

  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  final List<Timer> _timers = [];
  List<_SliceRender> _cachedRenders = const [];

  @override
  void initState() {
    super.initState();
    _solid = widget.initial3D;
    _initSprings(animateEntrance: true);
    _ticker = createTicker(_onTick);
    _scheduleEntrance();
  }

  @override
  void didUpdateWidget(covariant BudgetDonut oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slices.length != widget.slices.length) {
      _sel = null;
      _prevSel = null;
      _hot = null;
      _topSlice = null;
      _initSprings(animateEntrance: false);
    }
  }

  void _initSprings({required bool animateEntrance}) {
    final n = widget.slices.length;
    final solidVal = _solid ? 1.0 : 0.0;
    _lift = List.generate(n, (_) => _Spring(0));
    _hov = List.generate(n, (_) => _Spring(0));
    _dropSprings = List.generate(n, (_) => _Spring(animateEntrance ? 1 : 0));
    _rise = List.generate(n, (_) => _Spring(solidVal));
    _tip = _Spring(solidVal);
  }

  void _scheduleEntrance() {
    _clearTimers();
    for (var i = 0; i < widget.slices.length; i++) {
      _timers.add(
        Timer(Duration(milliseconds: 90 + i * 80), () {
          if (!mounted || i >= _dropSprings.length) return;
          if (MediaQuery.disableAnimationsOf(context)) {
            _dropSprings[i].x = 0;
            _dropSprings[i].to = 0;
            _dropSprings[i].v = 0;
            setState(() {});
            return;
          }
          _dropSprings[i].to = 0;
          _kick();
        }),
      );
    }
  }

  void _clearTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  @override
  void dispose() {
    _clearTimers();
    _ticker.dispose();
    super.dispose();
  }

  void _kick() {
    if (_ticker.isActive) return;
    _lastElapsed = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final rawDt = _lastElapsed == Duration.zero
        ? 1 / 60
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final dt = math.min(1 / 30, rawDt.clamp(0.0, 1 / 30));

    var moving = false;
    void run(_Spring s, double k, double c) {
      /* two half steps keep a stiff spring stable at 30fps */
      for (var n = 0; n < 2; n++) {
        final a = -k * (s.x - s.to) - c * s.v;
        s.v += a * (dt / 2);
        s.x += s.v * (dt / 2);
      }
      if (s.settled) {
        s.x = s.to;
        s.v = 0;
      } else {
        moving = true;
      }
    }

    for (final s in _lift) {
      run(s, 320, 22); /* zeta 0.61: up a touch past, settles */
    }
    for (final s in _hov) {
      run(s, 500, 40);
    }
    for (final s in _dropSprings) {
      run(s, 260, 20);
    }
    run(_tip, 40, 12.6); /* critically damped: never tips past flat */
    for (final s in _rise) {
      run(s, 190, 17);
    }

    if (!moving) {
      _ticker.stop();
    }
    if (mounted) setState(() {});
  }

  void _setView(bool solid) {
    if (_solid == solid) return;
    setState(() => _solid = solid);
    _clearTimers();
    final to = solid ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _tip.x = _tip.to = to;
      _tip.v = 0;
      for (final s in _rise) {
        s.x = s.to = to;
        s.v = 0;
      }
      setState(() {});
      return;
    }
    for (var i = 0; i < _rise.length; i++) {
      _timers.add(
        Timer(Duration(milliseconds: solid ? 300 + i * 70 : i * 30), () {
          if (!mounted || i >= _rise.length) return;
          _rise[i].to = to;
          _kick();
        }),
      );
    }
    _timers.add(
      Timer(Duration(milliseconds: solid ? 0 : 110), () {
        if (!mounted) return;
        _tip.to = to;
        _kick();
      }),
    );
  }

  void _pick(int? index) {
    final next = index == _sel ? null : index;
    final reduced = MediaQuery.disableAnimationsOf(context);
    for (var k = 0; k < _lift.length; k++) {
      final target = k == next ? 1.0 : 0.0;
      _lift[k].to = target;
      if (reduced) {
        _lift[k].x = target;
        _lift[k].v = 0;
      }
    }
    if (next != null) {
      _topSlice = next;
    }
    _prevSel = _sel;
    setState(() => _sel = next);
    if (!reduced) _kick();
  }

  void _point(int? index) {
    if (index == _hot) return;
    final reduced = MediaQuery.disableAnimationsOf(context);
    for (var k = 0; k < _hov.length; k++) {
      final target = k == index ? 1.0 : 0.0;
      _hov[k].to = target;
      if (reduced) {
        _hov[k].x = target;
        _hov[k].v = 0;
      }
    }
    setState(() => _hot = index);
    if (!reduced) _kick();
  }

  int _totalValue() =>
      widget.slices.fold<int>(0, (sum, item) => sum + item.value);

  List<(double, double)> _computeSpans(int total) {
    if (total <= 0 || widget.slices.isEmpty) return const [];
    var a = 0.0;
    return [
      for (final s in widget.slices)
        () {
          final start = a;
          a += (s.value / total) * 360.0;
          return (start, a);
        }(),
    ];
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;
  static double _rad(double deg) => ((deg - 90) * math.pi) / 180;

  /* a slice from above, clockwise. Each corner is a small circle touching
     both the arc and the cut */
  List<Offset> _outline(
      double a0, double a1, double ri, double ro, double cornerR) {
    final spanDeg = (a1 - a0).abs();
    if (spanDeg >= 359.5) {
      // Full 360° ring when only one status exists: simple outer ring
      // with a tiny hair seam so facing() and wall extrusion stay clean.
      a1 = a0 + 358.5;
    }
    final safeRi = math.max(10.0, ri);
    final safeRo = math.max(safeRi + 8.0, ro);
    final spanRad = (a1 - a0) * math.pi / 180;

    // Clamp corner radius & gap so narrow slices never invert asin().
    final maxCorner = math.min(cornerR, (safeRo - safeRi) * 0.42);
    final effGap = widget.slices.length <= 1 ? 1.5 : _gap;
    var c = maxCorner;
    var off = effGap / 2 + c;
    final maxInnerChord = (safeRi + c) * math.sin(spanRad * 0.44);
    if (off > maxInnerChord) {
      final scale = maxInnerChord / math.max(0.001, off);
      c *= scale;
      off = maxInnerChord;
    }

    final pts = <Offset>[];
    void bend(
        double x, double y, double rr, double from, double to, int steps) {
      final count = math.max(2, steps);
      for (var k = 0; k <= count; k++) {
        final f = from + ((to - from) * k) / count;
        pts.add(Offset(x + rr * math.cos(f), y + rr * math.sin(f)));
      }
    }

    final A = _rad(a0);
    final B = _rad(a1);
    const Q = math.pi / 2;
    final go = math.asin((off / math.max(1.0, safeRo - c)).clamp(-0.98, 0.98));
    final gi = math.asin((off / math.max(1.0, safeRi + c)).clamp(-0.98, 0.98));
    Offset at(double t, double rr) => Offset(rr * math.cos(t), rr * math.sin(t));

    final p1 = at(A + go, safeRo - c);
    bend(p1.dx, p1.dy, c, A - Q, A + go, 5);
    bend(0, 0, safeRo, A + go, B - go, math.max(4, ((a1 - a0) / 4).ceil()));
    final p2 = at(B - go, safeRo - c);
    bend(p2.dx, p2.dy, c, B - go, B + Q, 5);
    final p3 = at(B - gi, safeRi + c);
    bend(p3.dx, p3.dy, c, B + Q, B - gi + math.pi, 5);
    bend(0, 0, safeRi, B - gi, A + gi, math.max(4, ((a1 - a0) / 4).ceil()));
    final p4 = at(A + gi, safeRi + c);
    bend(p4.dx, p4.dy, c, A + gi - math.pi, A - Q, 5);

    /* deduplicate touching corner endpoints */
    final clean = <Offset>[];
    for (var k = 0; k < pts.length; k++) {
      final p = pts[k];
      final q = pts[(k + 1) % pts.length];
      if ((p - q).distance > 1e-3) {
        clean.add(p);
      }
    }
    return clean;
  }

  /* stretches of an outline that face you: the ones running right to left */
  List<List<Offset>> _facing(List<Offset> pts) {
    final n = pts.length;
    if (n < 3) return const [];
    final runs = <List<Offset>>[];
    final near = List<bool>.generate(
      n,
      (k) => pts[(k + 1) % n].dx < pts[k].dx - 1e-6,
    );
    var start = -1;
    for (var k = 0; k < n; k++) {
      if (near[k] && !near[(k + n - 1) % n]) {
        start = k;
        break;
      }
    }
    if (start < 0) return const [];
    for (var k = 0; k < n; k++) {
      final j = (start + k) % n;
      if (!near[j]) continue;
      if (!near[(j + n - 1) % n]) {
        runs.add([pts[j]]);
      }
      runs.last.add(pts[(j + 1) % n]);
    }
    return runs;
  }

  Path _pathFromPoints(List<Offset> pts) {
    final path = Path();
    if (pts.isEmpty) return path;
    path.moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(pts[i].dx, pts[i].dy);
    }
    path.close();
    return path;
  }

  List<_SliceRender> _buildRenders(List<(double, double)> spans) {
    final t = _tip.x.clamp(0.0, 1.0);
    final tilt = _mix(_tiltFlat, _tilt3D, t);
    final big = _mix(_bigFlat, _big3D, t);
    final table = _cy + (widget.depth / 2) * t;
    final roundR = _mix(_roundFlat, _round3D, t);

    final renders = <_SliceRender>[];
    for (var i = 0; i < spans.length; i++) {
      final (s0, s1) = spans[i];
      final turn = 360 * t;
      final m = _rad((s0 + s1) / 2 + turn);
      final L = _lift[i].x;
      final up = _hov[i].x * (1 - L.clamp(0.0, 1.0));
      final d = _dropSprings[i].x;
      final ro = big + (L * _swell + up * 2 - d * 14) * (1 - t);
      final ri = (big * widget.hole) / 100 - d * 14 * (1 - t);
      final pts = _outline(s0 + turn, s1 + turn, ri, ro, roundR);
      final tall = math.max(0.0, widget.depth * _rise[i].x);
      final ox = _cx + math.cos(m) * L * _liftOut * t;
      final oy = table +
          math.sin(m) * L * _liftOut * t * tilt -
          (L * _liftUp * (1 - math.max(0.0, math.sin(m))) +
                  up * 3 +
                  d * _drop) *
              t;

      Offset project(Offset p, double z) =>
          Offset(ox + p.dx, oy + p.dy * tilt - z);

      final topPts = [for (final p in pts) project(p, tall)];
      final topPath = _pathFromPoints(topPts);

      final walls = <_WallRender>[];
      if (tall >= 0.3) {
        for (final run in _facing(pts)) {
          final wallPts = <Offset>[
            for (final p in run) project(p, tall + 0.5),
            for (final p in run.reversed) project(p, 0),
          ];
          final avgY =
              run.fold<double>(0, (sum, p) => sum + p.dy) / run.length;
          walls.add(
            _WallRender(
              path: _pathFromPoints(wallPts),
              y: avgY,
              sliceIndex: i,
            ),
          );
        }
      }
      renders.add(_SliceRender(topPath: topPath, walls: walls));
    }
    return renders;
  }

  int? _hitTest(Offset localPos, double scale) {
    if (scale <= 0 || _cachedRenders.isEmpty) return null;
    final p = Offset(localPos.dx / scale, localPos.dy / scale);
    final last = _topSlice != null &&
            _topSlice! < _lift.length &&
            _lift[_topSlice!].x > 0.08
        ? _topSlice
        : null;
    if (last != null && _cachedRenders[last].topPath.contains(p)) {
      return last;
    }
    for (var i = _cachedRenders.length - 1; i >= 0; i--) {
      if (i == last) continue;
      if (_cachedRenders[i].topPath.contains(p)) {
        return i;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final total = _totalValue();
    final spans = _computeSpans(total);
    _cachedRenders = _buildRenders(spans);

    final last = _topSlice != null &&
            _topSlice! < _lift.length &&
            _lift[_topSlice!].x > 0.08
        ? _topSlice
        : null;

    final shownValue = _sel == null ? total : widget.slices[_sel!].value;
    final shownLabel =
        _sel == null ? widget.centerSubtitle : widget.slices[_sel!].label;
    final goingUp = _sel == null ? _prevSel != null : true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: title + Bencho 3D/Flat segmented control
        Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            _ViewSegmentedControl(
              is3D: _solid,
              onChanged: _setView,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // Responsive 3D/Flat Canvas Plot + Rolling Center Figure
        LayoutBuilder(
          builder: (context, constraints) {
            final availW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : _plotW;
            final scale = math.min(1.0, availW / _plotW);
            final drawW = _plotW * scale;
            final drawH = _plotH * scale;

            return Center(
              child: SizedBox(
                width: drawW,
                height: drawH,
                child: MouseRegion(
                  cursor: _hot != null
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  onHover: (e) => _point(_hitTest(e.localPosition, scale)),
                  onExit: (_) => _point(null),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) {
                      final hit = _hitTest(details.localPosition, scale);
                      if (hit != null) {
                        _pick(hit);
                      } else if (_sel != null) {
                        _pick(null);
                      }
                    },
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: Size(drawW, drawH),
                          painter: _BudgetDonutPainter(
                            scale: scale,
                            slices: widget.slices,
                            renders: _cachedRenders,
                            selectedIndex: _sel,
                            lastIndex: last,
                            dropValues: [for (final s in _dropSprings) s.x],
                          ),
                        ),
                        // Center rolling count
                        IgnorePointer(
                          child: Semantics(
                            liveRegion: true,
                            label: '$shownLabel: $shownValue',
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _RollingCount(
                                  value: '$shownValue',
                                  up: goingUp,
                                  fontSize: (28 * scale).clamp(20.0, 30.0),
                                ),
                                Text(
                                  shownLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.muted.copyWith(
                                    fontSize: (11.5 * scale).clamp(10.0, 12.0),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.md),

        // Interactive Legend Pills (never collides with the ring!)
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < widget.slices.length; i++)
              _LegendPill(
                slice: widget.slices[i],
                percent: total > 0
                    ? ((widget.slices[i].value / total) * 100).round()
                    : 0,
                selected: _sel == i,
                dimmed: _sel != null && _sel != i,
                onTap: () => _pick(i),
                onHover: (hovering) => _point(hovering ? i : null),
              ),
          ],
        ),
      ],
    );
  }
}

class _BudgetDonutPainter extends CustomPainter {
  const _BudgetDonutPainter({
    required this.scale,
    required this.slices,
    required this.renders,
    required this.selectedIndex,
    required this.lastIndex,
    required this.dropValues,
  });

  final double scale;
  final List<BudgetDonutSlice> slices;
  final List<_SliceRender> renders;
  final int? selectedIndex;
  final int? lastIndex;
  final List<double> dropValues;

  Color _topColor(int i) {
    final dim = selectedIndex != null && selectedIndex != i;
    final base = dim
        ? Color.lerp(AppColors.card, AppColors.text, 0.10)!
        : slices[i].color;
    final alpha = math.pow((1 - dropValues[i]).clamp(0.0, 1.0), 2).toDouble();
    return base.withValues(alpha: alpha);
  }

  Color _wallColor(int i) {
    final dim = selectedIndex != null && selectedIndex != i;
    final base = dim
        ? Color.lerp(AppColors.card, AppColors.text, 0.20)!
        : Color.lerp(slices[i].color, Colors.black, 0.22)!;
    final alpha = math.pow((1 - dropValues[i]).clamp(0.0, 1.0), 2).toDouble();
    return base.withValues(alpha: alpha);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale, scale);

    final paint = Paint()..style = PaintingStyle.fill;
    final rest = [
      for (var i = 0; i < renders.length; i++)
        if (i != lastIndex) i,
    ];

    // 1. Far-to-near walls for resting slices
    final walls = <_WallRender>[
      for (final i in rest) ...renders[i].walls,
    ]..sort((a, b) => a.y.compareTo(b.y));

    for (final w in walls) {
      paint.color = _wallColor(w.sliceIndex);
      canvas.drawPath(w.path, paint);
    }

    // 2. Resting tops
    for (final i in rest) {
      paint.color = _topColor(i);
      canvas.drawPath(renders[i].topPath, paint);
    }

    // 3. Lifted slice last so it never sinks under neighbours
    if (lastIndex != null && lastIndex! < renders.length) {
      final i = lastIndex!;
      for (final w in renders[i].walls) {
        paint.color = _wallColor(i);
        canvas.drawPath(w.path, paint);
      }
      paint.color = _topColor(i);
      canvas.drawPath(renders[i].topPath, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BudgetDonutPainter oldDelegate) => true;
}

class _ViewSegmentedControl extends StatelessWidget {
  const _ViewSegmentedControl({
    required this.is3D,
    required this.onChanged,
  });

  final bool is3D;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Chart view mode',
      child: Container(
        height: 34,
        width: 100,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: AppColors.text.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.line),
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              duration: reduced ? Duration.zero : const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              alignment: is3D ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.line),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 2,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onChanged(true),
                    child: Center(
                      child: Text(
                        '3D',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: is3D ? FontWeight.w600 : FontWeight.w500,
                          color: is3D ? AppColors.text : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onChanged(false),
                    child: Center(
                      child: Text(
                        'Flat',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: !is3D ? FontWeight.w600 : FontWeight.w500,
                          color: !is3D ? AppColors.text : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RollingCount extends StatelessWidget {
  const _RollingCount({
    required this.value,
    required this.up,
    required this.fontSize,
  });

  final String value;
  final bool up;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        if (reduced) return FadeTransition(opacity: animation, child: child);
        final offset = Tween<Offset>(
          begin: Offset(0, up ? 0.3 : -0.3),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: offset, child: child),
        );
      },
      child: Text(
        value,
        key: ValueKey(value),
        style: TextStyle(
          fontSize: fontSize,
          height: 1.15,
          fontWeight: FontWeight.w700,
          color: AppColors.text,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({
    required this.slice,
    required this.percent,
    required this.selected,
    required this.dimmed,
    required this.onTap,
    required this.onHover,
  });

  final BudgetDonutSlice slice;
  final int percent;
  final bool selected;
  final bool dimmed;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  @override
  Widget build(BuildContext context) {
    final dotColor = dimmed
        ? Color.lerp(AppColors.card, AppColors.text, 0.22)!
        : slice.color;
    return Semantics(
      button: true,
      selected: selected,
      label: '${slice.label}: ${slice.value} ($percent percent)',
      child: MouseRegion(
        onEnter: (_) => onHover(true),
        onExit: (_) => onHover(false),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.text.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected
                    ? AppColors.line
                    : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  slice.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: dimmed ? AppColors.muted : AppColors.text,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '${slice.value} · $percent%',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

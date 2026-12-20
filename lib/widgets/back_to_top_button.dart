import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Native Flutter port of beUI's `BackToTop` floating action button.
/// Appears with a crisp spring transition after scrolling past [showThreshold],
/// displays a subtle circular scroll-progress ring around its rim, and
/// smoothly scrolls back to the top (respecting reduced-motion preferences).
class BackToTopButton extends StatefulWidget {
  const BackToTopButton({
    super.key,
    required this.scrollController,
    required this.onPressed,
    this.showThreshold = 320,
  });

  final ScrollController scrollController;
  final VoidCallback onPressed;
  final double showThreshold;

  @override
  State<BackToTopButton> createState() => _BackToTopButtonState();
}

class _BackToTopButtonState extends State<BackToTopButton> {
  final ValueNotifier<double> _progress = ValueNotifier<double>(0);
  final ValueNotifier<bool> _visible = ValueNotifier<bool>(false);
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant BackToTopButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      widget.scrollController.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    _progress.dispose();
    _visible.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!widget.scrollController.hasClients) return;
    final pos = widget.scrollController.position;
    final offset = pos.pixels;
    final maxExtent = pos.maxScrollExtent;
    final shouldShow = offset >= widget.showThreshold;
    if (_visible.value != shouldShow) {
      _visible.value = shouldShow;
    }
    if (!shouldShow) return;
    final nextProgress =
        maxExtent > 0 ? (offset / maxExtent).clamp(0.0, 1.0) : 0.0;
    if ((nextProgress - _progress.value).abs() >= 0.025) {
      _progress.value = nextProgress;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 240);

    return RepaintBoundary(
      child: ValueListenableBuilder<bool>(
        valueListenable: _visible,
      builder: (context, visible, _) {
        return IgnorePointer(
          ignoring: !visible,
          child: AnimatedOpacity(
            opacity: visible ? 1.0 : 0.0,
            duration: duration,
            curve: Curves.easeOutCubic,
            child: AnimatedScale(
              scale: visible ? (_pressed ? 0.92 : (_hovered ? 1.06 : 1.0)) : 0.78,
              duration: duration,
              curve: Curves.easeOutBack,
              child: Tooltip(
                message: 'Back to top',
                child: Semantics(
                  button: true,
                  label: 'Back to top',
                  child: MouseRegion(
                    onEnter: (_) => setState(() => _hovered = true),
                    onExit: (_) => setState(() {
                      _hovered = false;
                      _pressed = false;
                    }),
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTapDown: (_) => setState(() => _pressed = true),
                      onTapUp: (_) => setState(() => _pressed = false),
                      onTapCancel: () => setState(() => _pressed = false),
                      child: Material(
                        color: AppColors.card,
                        shape: const CircleBorder(),
                        elevation: 4,
                        shadowColor: AppColors.text.withValues(alpha: 0.18),
                        child: InkWell(
                          onTap: widget.onPressed,
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: ValueListenableBuilder<double>(
                              valueListenable: _progress,
                              builder: (context, progress, child) => CustomPaint(
                                foregroundPainter: _ScrollRingPainter(
                                  progress: progress,
                                  trackColor:
                                      AppColors.accent.withValues(alpha: 0.16),
                                  progressColor: AppColors.accent,
                                ),
                                child: child,
                              ),
                              child: AnimatedSlide(
                                offset: _hovered && !reduceMotion
                                    ? const Offset(0, -0.08)
                                    : Offset.zero,
                                duration: const Duration(milliseconds: 160),
                                curve: Curves.easeOutCubic,
                                child: const Center(
                                  child: Icon(
                                    Icons.arrow_upward_rounded,
                                    size: 20,
                                    color: AppColors.text,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      ),
    );
  }
}

class _ScrollRingPainter extends CustomPainter {
  const _ScrollRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 2.5;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;
    final activePaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScrollRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

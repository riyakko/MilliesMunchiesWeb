import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Native Flutter port of beUI's `BookmarkButton`.
/// Springs upward with an elastic pop and subtle golden sparkle burst when
/// saved, and settles cleanly back to an outline bookmark when unsaved.
/// Respects `MediaQuery.disableAnimationsOf(context)` and exposes full WCAG
/// toggle semantics + 44x44 touch target.
class BookmarkButton extends StatefulWidget {
  const BookmarkButton({
    super.key,
    required this.saved,
    required this.onToggle,
    this.itemLabel = 'treat',
  });

  final bool saved;
  final VoidCallback onToggle;
  final String itemLabel;

  @override
  State<BookmarkButton> createState() => _BookmarkButtonState();
}

class _BookmarkButtonState extends State<BookmarkButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didUpdateWidget(covariant BookmarkButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.saved && widget.saved) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      if (!reduceMotion) {
        _controller.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final label = widget.saved
        ? 'Remove ${widget.itemLabel} from favorites'
        : 'Save ${widget.itemLabel} to favorites';

    return Tooltip(
      message: widget.saved ? 'Saved to favorites' : 'Save to favorites',
      child: Semantics(
        button: true,
        toggled: widget.saved,
        label: label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: widget.onToggle,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final t = _controller.value;
                    double popScale = 1.0;
                    double liftY = 0.0;
                    if (!reduceMotion && _controller.isAnimating) {
                      if (t < 0.35) {
                        final p = t / 0.35;
                        popScale = 1.0 + 0.24 * Curves.easeOut.transform(p);
                        liftY = -3.0 * Curves.easeOut.transform(p);
                      } else {
                        final p = (t - 0.35) / 0.65;
                        popScale =
                            1.24 - 0.24 * Curves.elasticOut.transform(p);
                        liftY = -3.0 * (1.0 - Curves.easeOut.transform(p));
                      }
                    }

                    final interactiveScale =
                        _pressed ? 0.88 : (_hovered ? 1.06 : 1.0);

                    return CustomPaint(
                      painter: (!reduceMotion && _controller.isAnimating)
                          ? _BookmarkSparksPainter(
                              progress: t,
                              color: AppColors.gold,
                            )
                          : null,
                      child: Transform.translate(
                        offset: Offset(0, liftY),
                        child: Transform.scale(
                          scale: popScale * interactiveScale,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: AnimatedContainer(
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: widget.saved
                          ? AppColors.accent
                          : AppColors.card.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.saved
                            ? AppColors.accent
                            : AppColors.accent.withValues(alpha: 0.22),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.text.withValues(alpha: 0.14),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(
                      widget.saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      size: 18,
                      color: widget.saved ? Colors.white : AppColors.text,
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

class _BookmarkSparksPainter extends CustomPainter {
  const _BookmarkSparksPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final radius = 14.0 + Curves.easeOutCubic.transform(progress) * 14.0;
    final dotSize = (1.0 - progress) * 2.6;

    final paint = Paint()..color = color.withValues(alpha: opacity);
    const count = 6;
    for (var i = 0; i < count; i++) {
      final angle = (i * 2 * math.pi / count) - math.pi / 2;
      final offset = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawCircle(offset, dotSize, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BookmarkSparksPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

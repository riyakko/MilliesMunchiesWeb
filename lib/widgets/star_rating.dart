import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Native Flutter adaptation of @beui/star-rating.
///
/// Hovering lifts the star under the pointer and previews the score in a
/// lighter gold tint. Picking a higher score sends a wave down the row with
/// staggered hops and a burst of sparks on the chosen star; lowering drains
/// cleanly right-to-left. Supports keyboard arrow keys, Home, and End.
class StarRating extends StatefulWidget {
  const StarRating({
    super.key,
    required this.value,
    this.onValueChange,
    this.max = 5,
    this.size = 24,
    this.readOnly = false,
    this.disabled = false,
  });

  final int value;
  final ValueChanged<int>? onValueChange;
  final int max;
  final double size;
  final bool readOnly;
  final bool disabled;

  @override
  State<StarRating> createState() => _StarRatingState();
}

class _StarRatingState extends State<StarRating>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveController;
  int? _hoverIndex;
  int _sparkStar = -1;
  bool _rising = true;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant StarRating oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      _rising = widget.value > oldWidget.value;
      _sparkStar = _rising ? widget.value : -1;
      if (reduceMotion) {
        _waveController.value = 1.0;
      } else {
        _waveController.forward(from: 0.0);
      }
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  bool get _interactive =>
      !widget.readOnly && !widget.disabled && widget.onValueChange != null;

  void _select(int rating) {
    if (!_interactive) return;
    final clamped = rating.clamp(1, widget.max);
    widget.onValueChange?.call(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final previewScore = _hoverIndex ?? widget.value;

    return Semantics(
      label: 'Rating: ${widget.value} of ${widget.max} stars',
      child: Opacity(
        opacity: widget.disabled ? 0.45 : 1.0,
        child: CallbackShortcuts(
          bindings: _interactive
              ? {
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                      _select(widget.value + 1),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      _select(widget.value + 1),
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                      _select(widget.value - 1),
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      _select(widget.value - 1),
                  const SingleActivator(LogicalKeyboardKey.home): () =>
                      _select(1),
                  const SingleActivator(LogicalKeyboardKey.end): () =>
                      _select(widget.max),
                }
              : const {},
          child: Focus(
            canRequestFocus: _interactive,
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _waveController,
                builder: (context, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var star = 1; star <= widget.max; star++)
                        _buildStar(
                          star: star,
                          previewScore: previewScore,
                          reduceMotion: reduceMotion,
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStar({
    required int star,
    required int previewScore,
    required bool reduceMotion,
  }) {
    final isFilled = star <= widget.value;
    final isPreview = _hoverIndex != null && star <= previewScore && !isFilled;
    final isHovered = _hoverIndex == star;

    var scale = 1.0;
    var offsetY = 0.0;
    var sparkProgress = 0.0;

    if (!reduceMotion && _waveController.isAnimating) {
      final t = _waveController.value;
      final order = _rising ? (star - 1) : (widget.max - star);
      final start = (order / math.max(widget.max + 1, 1)) * 0.45;
      final localT = ((t - start) / 0.55).clamp(0.0, 1.0);
      if (_rising && isFilled) {
        final hop = math.sin(localT * math.pi);
        scale = 1.0 + (0.24 * hop);
        offsetY = -4.0 * hop;
      }
      if (star == _sparkStar) {
        sparkProgress = localT;
      }
    }

    if (!reduceMotion && isHovered && _interactive) {
      scale *= 1.15;
      offsetY -= 2.0;
    }

    final color = isFilled
        ? AppColors.starFilled
        : isPreview
            ? AppColors.starFilled.withValues(alpha: 0.48)
            : AppColors.muted.withValues(alpha: 0.35);

    return Tooltip(
      message: '$star of ${widget.max} stars',
      child: Semantics(
        button: _interactive,
        selected: star == widget.value,
        label: '$star of ${widget.max} stars',
        child: MouseRegion(
          cursor: _interactive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter:
              _interactive ? (_) => setState(() => _hoverIndex = star) : null,
          onExit:
              _interactive ? (_) => setState(() => _hoverIndex = null) : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _interactive ? () => _select(star) : null,
            child: SizedBox(
              width: math.max(widget.size + 8, 32),
              height: math.max(widget.size + 8, 32),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  if (sparkProgress > 0 && sparkProgress < 1)
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size.square(widget.size * 1.9),
                        painter: _StarSparksPainter(
                          progress: sparkProgress,
                          color: AppColors.starFilled,
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(0, offsetY),
                    child: Transform.scale(
                      scale: scale,
                      child: Icon(
                        isFilled || isPreview
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: widget.size,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StarSparksPainter extends CustomPainter {
  const _StarSparksPainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width * 0.48;
    final fade = (1.0 - progress).clamp(0.0, 1.0);
    final paint = Paint()
      ..color = color.withValues(alpha: fade * 0.85)
      ..strokeWidth = 2.0 * fade
      ..strokeCap = StrokeCap.round;

    const rayCount = 6;
    for (var i = 0; i < rayCount; i++) {
      final angle = (2 * math.pi * i / rayCount) - (math.pi / 2);
      final r1 = maxR * (0.35 + progress * 0.45);
      final r2 = maxR * (0.55 + progress * 0.45);
      canvas.drawLine(
        center + Offset(math.cos(angle) * r1, math.sin(angle) * r1),
        center + Offset(math.cos(angle) * r2, math.sin(angle) * r2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StarSparksPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

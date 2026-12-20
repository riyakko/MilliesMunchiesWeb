import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import 'gradient_button.dart';

/// Shows a celebratory "Order Confirmed" dialog featuring a Flutter port of
/// transitions.dev's "Success check" animation (animated circle stroke draw +
/// checkmark path draw with spring pop, instant under reduced motion).
///
/// Returns `true` if the signed-in user chose to view their orders, or `false`
/// if they chose to continue browsing (or dismissed the modal).
Future<bool> showOrderSuccessDialog(
  BuildContext context, {
  required bool isAuthenticated,
  String? actionLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _OrderSuccessDialog(
      isAuthenticated: isAuthenticated,
      actionLabel: actionLabel ??
          (isAuthenticated ? 'View My Orders' : 'Back to Menu'),
    ),
  );
  return result ?? false;
}

class _OrderSuccessDialog extends StatelessWidget {
  const _OrderSuccessDialog({
    required this.isAuthenticated,
    required this.actionLabel,
  });

  final bool isAuthenticated;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SuccessCheckBadge(size: 76),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Order Confirmed!',
                  style: textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  isAuthenticated
                      ? 'Your treats are in the kitchen queue. You can track live status updates anytime in My Orders.'
                      : 'Your guest order has been received! Contact the bakery if you need any updates.',
                  style: AppText.muted.copyWith(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                GradientButton(
                  expand: true,
                  onPressed: () =>
                      Navigator.of(context).pop(isAuthenticated),
                  child: Text(actionLabel),
                ),
                if (isAuthenticated) ...[
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Continue Browsing'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SuccessCheckBadge extends StatefulWidget {
  const SuccessCheckBadge({
    super.key,
    this.size = 72,
  });

  final double size;

  @override
  State<SuccessCheckBadge> createState() => _SuccessCheckBadgeState();
}

class _SuccessCheckBadgeState extends State<SuccessCheckBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final circleT = Curves.easeOutCubic.transform(
            (t / 0.52).clamp(0.0, 1.0),
          );
          final checkT = Curves.easeOutCubic.transform(
            ((t - 0.42) / 0.42).clamp(0.0, 1.0),
          );
          final popT = ((t - 0.72) / 0.28).clamp(0.0, 1.0);
          final scale = 1.0 + (0.08 * math.sin(popT * math.pi));

          return Transform.scale(
            scale: scale,
            child: SizedBox.square(
              dimension: widget.size,
              child: CustomPaint(
                painter: _SuccessCheckPainter(
                  circleProgress: circleT,
                  checkProgress: checkT,
                  fillColor: AppColors.flashSuccessBg,
                  strokeColor: AppColors.ok,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SuccessCheckPainter extends CustomPainter {
  const _SuccessCheckPainter({
    required this.circleProgress,
    required this.checkProgress,
    required this.fillColor,
    required this.strokeColor,
  });

  final double circleProgress;
  final double checkProgress;
  final Color fillColor;
  final Color strokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 3;

    // Soft green halo fill fades in with circle draw.
    final fillPaint = Paint()
      ..color = fillColor.withValues(alpha: circleProgress)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, fillPaint);

    // Animated outer circle stroke.
    final ringPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * circleProgress,
      false,
      ringPaint,
    );

    if (checkProgress <= 0) return;

    // Animated checkmark draw (short leg -> long leg).
    final p1 = Offset(size.width * 0.29, size.height * 0.52);
    final p2 = Offset(size.width * 0.44, size.height * 0.66);
    final p3 = Offset(size.width * 0.72, size.height * 0.36);

    final checkPaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final path = Path()..moveTo(p1.dx, p1.dy);
    const split = 0.38;
    if (checkProgress <= split) {
      final f = checkProgress / split;
      path.lineTo(
        p1.dx + (p2.dx - p1.dx) * f,
        p1.dy + (p2.dy - p1.dy) * f,
      );
    } else {
      final f = (checkProgress - split) / (1.0 - split);
      path.lineTo(p2.dx, p2.dy);
      path.lineTo(
        p2.dx + (p3.dx - p2.dx) * f,
        p2.dy + (p3.dy - p2.dy) * f,
      );
    }
    canvas.drawPath(path, checkPaint);
  }

  @override
  bool shouldRepaint(covariant _SuccessCheckPainter oldDelegate) =>
      oldDelegate.circleProgress != circleProgress ||
      oldDelegate.checkProgress != checkProgress;
}

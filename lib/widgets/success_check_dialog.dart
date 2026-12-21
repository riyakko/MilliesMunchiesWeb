import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../utils/order_ticket.dart';
import 'gradient_button.dart';

/// Shows a celebratory "Order Confirmed" dialog featuring a Flutter port of
/// transitions.dev's "Success check" animation (animated circle stroke draw +
/// checkmark path draw with spring pop, instant under reduced motion).
///
/// When [orderId] is provided, displays a copyable Order Ticket (e.g. `MM-0010`)
/// so even guest users can track their order status anytime.
///
/// Returns `true` if the user chose to view/track their order, or `false`
/// if they chose to continue browsing (or dismissed the modal).
Future<bool> showOrderSuccessDialog(
  BuildContext context, {
  required bool isAuthenticated,
  int? orderId,
  String? actionLabel,
}) async {
  final canTrack = isAuthenticated || orderId != null;
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _OrderSuccessDialog(
      isAuthenticated: isAuthenticated,
      orderId: orderId,
      canTrack: canTrack,
      actionLabel: actionLabel ??
          (isAuthenticated
              ? 'View My Orders'
              : orderId != null
                  ? 'Track Order'
                  : 'Back to Menu'),
    ),
  );
  return result ?? false;
}

class _OrderSuccessDialog extends StatefulWidget {
  const _OrderSuccessDialog({
    required this.isAuthenticated,
    required this.orderId,
    required this.canTrack,
    required this.actionLabel,
  });

  final bool isAuthenticated;
  final int? orderId;
  final bool canTrack;
  final String actionLabel;

  @override
  State<_OrderSuccessDialog> createState() => _OrderSuccessDialogState();
}

class _OrderSuccessDialogState extends State<_OrderSuccessDialog> {
  bool _copied = false;

  Future<void> _copyTicket(String ticket) async {
    await Clipboard.setData(ClipboardData(text: ticket));
    if (!mounted) return;
    setState(() => _copied = true);
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ticket =
        widget.orderId != null ? formatOrderTicket(widget.orderId!) : null;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
                  widget.isAuthenticated
                      ? 'Your treats are in the kitchen queue. Track live status updates anytime in My Orders.'
                      : 'Save your order ticket below to check your live status anytime—no account needed.',
                  style: AppText.muted.copyWith(fontSize: 14),
                  textAlign: TextAlign.center,
                ),
                if (ticket != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.confirmation_number_outlined,
                          color: AppColors.accent,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Order Ticket',
                                style: AppText.muted.copyWith(fontSize: 11.5),
                              ),
                              Text(
                                ticket,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: AppColors.text,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _copyTicket(ticket),
                          icon: Icon(
                            _copied ? Icons.check_rounded : Icons.copy_rounded,
                            size: 16,
                          ),
                          label: Text(_copied ? 'Copied' : 'Copy'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                GradientButton(
                  expand: true,
                  onPressed: () =>
                      Navigator.of(context).pop(widget.canTrack),
                  child: Text(widget.actionLabel),
                ),
                if (widget.canTrack) ...[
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

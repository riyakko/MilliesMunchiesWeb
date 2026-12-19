import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Native Flutter adaptation of @beui/add-to-cart.
///
/// A single pill that morphs between `+ Add` (`quantity == 0`) and a quantity
/// stepper (`quantity > 0`): minus/trash and plus open out around a rolling
/// count, minus swaps to a trash icon on the last item (`quantity == 1`), and
/// removing the last item folds the stepper cleanly back into `+ Add`.
class AddToCartButton extends StatefulWidget {
  const AddToCartButton({
    super.key,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
    this.max = 99,
    this.disabled = false,
    this.addLabel = '+ Add',
  });

  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final int max;
  final bool disabled;
  final String addLabel;

  @override
  State<AddToCartButton> createState() => _AddToCartButtonState();
}

class _AddToCartButtonState extends State<AddToCartButton> {
  bool _pressed = false;
  bool _hovered = false;
  int _lastDelta = 1;

  @override
  void didUpdateWidget(covariant AddToCartButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.quantity != oldWidget.quantity) {
      _lastDelta = widget.quantity >= oldWidget.quantity ? 1 : -1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isStepper = widget.quantity > 0;
    final canIncrement = !widget.disabled && widget.quantity < widget.max;
    final canDecrement = !widget.disabled && widget.quantity > 0;

    return RepaintBoundary(
      child: Opacity(
        opacity: widget.disabled ? 0.5 : 1.0,
        child: AnimatedScale(
          scale: (!reduceMotion && _pressed && !isStepper) ? 0.95 : 1.0,
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            height: 36,
            decoration: BoxDecoration(
              gradient: isStepper ? null : AppGradients.primary,
              color: isStepper ? AppColors.accentDark : null,
              borderRadius: AppRadius.pill,
              boxShadow: widget.disabled
                  ? const []
                  : _hovered
                      ? const [
                          BoxShadow(
                            color: Color(0x4D6A4E42),
                            blurRadius: 14,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : AppShadows.button,
            ),
            child: AnimatedSize(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: AnimatedSwitcher(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeOut,
                child: !isStepper
                    ? _buildAddFace(context)
                    : _buildStepperFace(
                        context,
                        reduceMotion: reduceMotion,
                        canIncrement: canIncrement,
                        canDecrement: canDecrement,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddFace(BuildContext context) {
    return Material(
      key: const ValueKey('add-face'),
      type: MaterialType.transparency,
      child: Semantics(
        button: true,
        enabled: !widget.disabled,
        label: 'Add to cart',
        child: InkWell(
          borderRadius: AppRadius.pill,
          onTap: widget.disabled ? null : widget.onAdd,
          onHover: (v) => setState(() => _hovered = v),
          onHighlightChanged: (v) => setState(() => _pressed = v),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            child: Center(
              child: Text(
                widget.addLabel,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontSize: 13,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepperFace(
    BuildContext context, {
    required bool reduceMotion,
    required bool canIncrement,
    required bool canDecrement,
  }) {
    final isLastItem = widget.quantity == 1;
    return Row(
      key: const ValueKey('stepper-face'),
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepperIconKey(
          tooltip: isLastItem ? 'Remove from cart' : 'Remove one',
          icon: isLastItem ? Icons.delete_outline_rounded : Icons.remove_rounded,
          onPressed: canDecrement ? widget.onRemove : null,
          reduceMotion: reduceMotion,
        ),
        Semantics(
          liveRegion: true,
          label: 'Quantity ${widget.quantity}',
          child: SizedBox(
            width: 28,
            child: Center(
              child: AnimatedSwitcher(
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 170),
                transitionBuilder: (child, animation) {
                  if (reduceMotion) return child;
                  final dy = _lastDelta > 0 ? 0.45 : -0.45;
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(0, dy),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        ),
                      ),
                      child: child,
                    ),
                  );
                },
                child: Text(
                  '${widget.quantity}',
                  key: ValueKey(widget.quantity),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ),
          ),
        ),
        _StepperIconKey(
          tooltip: 'Add one',
          icon: Icons.add_rounded,
          onPressed: canIncrement ? widget.onAdd : null,
          reduceMotion: reduceMotion,
        ),
      ],
    );
  }
}

class _StepperIconKey extends StatefulWidget {
  const _StepperIconKey({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    required this.reduceMotion,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool reduceMotion;

  @override
  State<_StepperIconKey> createState() => _StepperIconKeyState();
}

class _StepperIconKeyState extends State<_StepperIconKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onPressed,
            onHighlightChanged:
                enabled ? (v) => setState(() => _pressed = v) : null,
            child: AnimatedScale(
              scale: (!widget.reduceMotion && _pressed) ? 0.86 : 1.0,
              duration: widget.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 110),
              curve: Curves.easeOut,
              child: SizedBox(
                width: 34,
                height: 36,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: widget.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: Icon(
                      widget.icon,
                      key: ValueKey(widget.icon),
                      size: 16,
                      color: enabled
                          ? AppColors.gold
                          : AppColors.gold.withValues(alpha: 0.35),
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

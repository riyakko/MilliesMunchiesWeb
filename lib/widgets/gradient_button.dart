import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// The `.btn-primary` / `.btn-order` pill: brown gradient + soft glow.
/// (ButtonStyle can't paint gradients, so this wraps an InkWell instead.)
///
/// - [small] matches `.btn-sm` / `.btn-order` (compact card button).
/// - [expand] makes it full width (use inside a bounded-width parent).
/// - [loading] shows a spinner and disables taps (form submissions).
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.small = false,
    this.expand = false,
    this.loading = false,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final IconData? icon;
  final bool small;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final base = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    final style = base.copyWith(color: Colors.white, fontSize: small ? 13 : 15);
    final padding = small
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 7)
        : const EdgeInsets.symmetric(horizontal: 22, vertical: 12);

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          )
        else if (icon != null)
          Icon(icon, size: small ? 16 : 18, color: Colors.white),
        if (loading || icon != null) const SizedBox(width: 8),
        Flexible(child: DefaultTextStyle(style: style, child: child)),
      ],
    );

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AppGradients.primary,
          borderRadius: AppRadius.pill,
          boxShadow: AppShadows.button,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: AppRadius.pill,
            onTap: enabled ? onPressed : null,
            child: Padding(padding: padding, child: content),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// The `.btn-primary` / `.btn-order` pill: brown gradient + soft glow.
///
/// - [small] matches `.btn-sm` / `.btn-order` (compact card button).
/// - [expand] makes it full width (use inside a bounded-width parent).
/// - [loading] shows a spinner and disables taps (form submissions).
class GradientButton extends StatefulWidget {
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
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.loading;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final base = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    final style =
        base.copyWith(color: Colors.white, fontSize: widget.small ? 13 : 15);
    final padding = widget.small
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 7)
        : const EdgeInsets.symmetric(horizontal: 22, vertical: 12);

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: widget.small ? 16 : 18, color: Colors.white),
        if (widget.loading || widget.icon != null) const SizedBox(width: 8),
        Flexible(child: DefaultTextStyle(style: style, child: widget.child)),
      ],
    );

    final targetScale = (!enabled || reduceMotion)
        ? 1.0
        : _pressed
            ? 0.96
            : 1.0;

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedScale(
        scale: targetScale,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: Opacity(
          opacity: enabled ? 1 : 0.5,
          child: AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            decoration: BoxDecoration(
              gradient: AppGradients.primary,
              borderRadius: AppRadius.pill,
              border: _focused
                  ? Border.all(color: AppColors.accentDark, width: 2)
                  : Border.all(color: Colors.transparent, width: 2),
              boxShadow: !enabled
                  ? const []
                  : _hovered
                      ? const [
                          BoxShadow(
                            color: Color(0x526A4E42),
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ]
                      : AppShadows.button,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: AppRadius.pill,
                onTap: enabled ? widget.onPressed : null,
                onHover: enabled
                    ? (value) => setState(() => _hovered = value)
                    : null,
                onFocusChange: (value) => setState(() => _focused = value),
                onHighlightChanged: enabled
                    ? (value) => setState(() => _pressed = value)
                    : null,
                child: Padding(padding: padding, child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

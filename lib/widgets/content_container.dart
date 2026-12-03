import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// `.container { width: min(1160px, 92%); margin: 0 auto; }`
/// Keeps content readable on web/tablet and gives phones a 4% side gutter.
class ContentContainer extends StatelessWidget {
  const ContentContainer({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.contentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth * 0.92;
        final width = available < maxWidth ? available : maxWidth;
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: width, child: child),
        );
      },
    );
  }
}

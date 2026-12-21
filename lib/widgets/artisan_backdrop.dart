import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Soft warm parchment wash + ultra-subtle cocoa dot grid for wide gutters.
///
/// Wrapped in a [RepaintBoundary] with `shouldRepaint => false` so it paints
/// once and adds zero per-frame scroll cost on Flutter Web CanvasKit.
class ArtisanBackdrop extends StatelessWidget {
  const ArtisanBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.35),
                    radius: 1.25,
                    colors: [
                      Color(0xFFFFF8EE), // warm sunlit cream center
                      AppColors.background, // #FFF4E3 base
                      Color(0xFFF6E7D2), // soft toasted parchment gutters
                    ],
                    stops: [0.0, 0.58, 1.0],
                  ),
                ),
                child: CustomPaint(
                  painter: _ParchmentDotPainter(),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _ParchmentDotPainter extends CustomPainter {
  const _ParchmentDotPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const step = 28.0;
    final paint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.055)
      ..style = PaintingStyle.fill;

    for (double y = step / 2; y < size.height; y += step) {
      for (double x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.15, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ParchmentDotPainter oldDelegate) => false;
}

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Typography from app.css: Playfair Display for headings/prices, Poppins for body.
///
/// google_fonts downloads the fonts on first use and caches them. For a fully
/// offline build, add the TTFs under assets/fonts, declare them in pubspec.yaml and
/// set `GoogleFonts.config.allowRuntimeFetching = false` in main().
abstract final class AppText {
  static TextStyle _heading(double size, FontWeight weight, {double height = 1.2}) =>
      GoogleFonts.playfairDisplay(
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: AppColors.text,
      );

  static TextStyle _body(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.text,
    double height = 1.5,
  }) =>
      GoogleFonts.poppins(
        fontSize: size,
        fontWeight: weight,
        height: height,
        color: color,
      );

  /// Material text roles mapped to the CSS type scale.
  static TextTheme get textTheme => TextTheme(
        // h1: clamp(2rem, 5vw, 3.2rem) → 32–51, weight 800
        displayLarge: _heading(51, FontWeight.w800),
        displayMedium: _heading(40, FontWeight.w800),
        displaySmall: _heading(32, FontWeight.w800),
        // h2: clamp(1.5rem, 3vw, 2.2rem) → 24–35, weight 700
        headlineLarge: _heading(35, FontWeight.w700),
        headlineMedium: _heading(28, FontWeight.w700),
        headlineSmall: _heading(24, FontWeight.w700),
        // h3 1.25rem (editorial heading) / h4 & UI controls (Poppins)
        titleLarge: _heading(20, FontWeight.w700),
        titleMedium: _body(15.5, weight: FontWeight.w600, height: 1.35),
        titleSmall: _body(14, weight: FontWeight.w600, height: 1.3),
        // body copy (p uses --muted at line-height 1.7; see [muted])
        bodyLarge: _body(16, height: 1.7),
        bodyMedium: _body(14.7, height: 1.6), // .92rem inputs / table cells ~14.4
        bodySmall: _body(12.5, color: AppColors.muted, height: 1.5),
        // buttons, labels, pills
        labelLarge: _body(15, weight: FontWeight.w600, height: 1.2),
        labelMedium: _body(13.6, weight: FontWeight.w600, height: 1.2),
        labelSmall: _body(12, weight: FontWeight.w700, height: 1.2),
      );

  // ── Named styles used by several screens ──────────────────────────────────

  /// <p> paragraphs: muted brown, 1.7 line height.
  static TextStyle get muted => _body(15, color: AppColors.muted, height: 1.7);

  /// .card-name (product title on a card): Poppins 15 / 700 for crisp UI legibility
  static TextStyle get cardName =>
      _body(15, weight: FontWeight.w700, height: 1.3);

  /// .card-price: Poppins 16.5 / 700 in accent colour with tabular figures
  static TextStyle get price => _body(
        16.5,
        weight: FontWeight.w700,
        color: AppColors.accent,
        height: 1.2,
      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// .modal-price: Poppins 24 / 700 in accent colour with tabular figures
  static TextStyle get modalPrice => _body(
        24,
        weight: FontWeight.w700,
        color: AppColors.accent,
        height: 1.2,
      ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// .cart-section-title: clean untracked section label
  static TextStyle get sectionLabel => _body(
        15,
        weight: FontWeight.w700,
        color: AppColors.muted,
        height: 1.2,
      );

  /// .hero-tag / .modal-tag: clean untracked chip text
  static TextStyle get tag => _body(
        12.5,
        weight: FontWeight.w600,
        color: AppColors.accent,
        height: 1.2,
      );
}

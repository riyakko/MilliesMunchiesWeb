import 'package:material_ui/material_ui.dart';

/// Brand palette — 1:1 with the `:root` variables in app.css (the source of truth;
/// REFACTOR_SUMMARY.md lists older colours that are no longer used).
abstract final class AppColors {
  // :root tokens
  static const background = Color(0xFFFFF4E3); // --bg
  static const card = Color(0xFFFFFCF6); // --card
  static const surface = Color(0xFFF5E6D0); // --surface
  static const text = Color(0xFF2D1A13); // --text
  static const muted = Color(0xFF6A4E42); // --muted
  static const accent = Color(0xFF6A4E42); // --accent
  static const accent2 = Color(0xFF8B6455); // --accent2
  static const accentDark = Color(0xFF4A3028); // --accent-dark
  static const gold = Color(0xFFC8A687); // --gold
  static const line = Color(0x2E6A4E42); // --line  rgba(106,78,66,.18)
  static const danger = Color(0xFFB43A3A); // --danger
  static const ok = Color(0xFF2D8A57); // --ok

  // Surfaces used directly in rules
  static const topbar = Color(0xEBFDF8F2); // .topbar rgba(253,248,242,.92)
  static const white = Colors.white;
  static const inputFill = Color(0xFFFAFAFA); // input background
  static const backdrop = Color(0x990A0400); // .modal-backdrop rgba(10,4,0,.6)

  // Stars (reviews)
  static const starFilled = Color(0xFFF5A623);
  static const starEmpty = Color(0xFFDDDDDD);

  // Hero gradient stops
  static const heroStart = Color(0xFFFFF4E3);
  static const heroMid = Color(0xFFF5E6D0);
  static const heroEnd = Color(0xFFEDD9BE);

  // Dark brown sections (footer, contact panel)
  static const footerStart = Color(0xFF2C1D14);
  static const footerEnd = Color(0xFF3E2D24);
  static const contactEnd = Color(0xFF5A3D2D);
  static const onDark = Color(0xFFF5E4D2); // footer / contact text
  static const onDarkMuted = Color(0xFFC8A58C); // footer links and body
  static const onDarkFaint = Color(0xFFA08070); // footer copyright

  // Flash messages (.flash.success / .flash.error)
  static const flashSuccessBg = Color(0xFFEDF9F0);
  static const flashSuccessFg = Color(0xFF1F6E42);
  static const flashErrorBg = Color(0xFFFDF0F0);
  static const flashErrorFg = Color(0xFF992222);

  /// The warm orange left over in app.css from an older palette (#D4621A). It still
  /// tints selected states: BYO size/flavor cards, payment options, the product
  /// category tag, the "Quick View" bar and the delivery notice. It is kept for
  /// pixel parity. To unify everything on the brown accent, change this one value
  /// to [accent].
  static const legacyTint = Color(0xFFD4621A);
}

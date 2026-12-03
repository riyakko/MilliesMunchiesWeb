import 'package:material_ui/material_ui.dart';

/// Spacing scale (rem → logical px at 16 px base used in app.css).
abstract final class AppSpacing {
  static const double xs = 4; // .25rem
  static const double sm = 8; // .5rem
  static const double md = 12; // .75rem
  static const double lg = 16; // 1rem
  static const double xl = 24; // 1.5rem
  static const double xxl = 32; // 2rem
  static const double section = 56; // 3.5rem — menu section padding
}

/// Corner radii: --radius 16, --radius-sm 10, pills 999, modals/hero 24.
abstract final class AppRadius {
  static const double card = 16;
  static const double input = 10;
  static const double chip = 12; // modal info tiles, flavor cards
  static const double tile = 14; // BYO size cards
  static const double modal = 24;
  static const pill = BorderRadius.all(Radius.circular(999));
  static const cardAll = BorderRadius.all(Radius.circular(card));
  static const inputAll = BorderRadius.all(Radius.circular(input));
  static const modalAll = BorderRadius.all(Radius.circular(modal));
}

/// Breakpoints taken from the @media rules in app.css.
abstract final class AppBreakpoints {
  static const double form = 640; // two-column form rows, contact card
  static const double split = 760; // cart/checkout/product detail go two-column
  static const double desktop = 860; // full nav bar, two-column hero
  static const double wide = 1060; // larger product cards
  static const double contentMaxWidth = 1160; // .container width:min(1160px,92%)

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktop;
  static bool isSplit(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= split;
}

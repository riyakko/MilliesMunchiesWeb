import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Gradients from app.css (CSS `135deg` = top-left → bottom-right).
abstract final class AppGradients {
  /// .btn-primary, .btn-order, .step-num, active category tab
  static const primary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.accent, AppColors.accent2],
  );

  /// .hero-section
  static const hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.heroStart, AppColors.heroMid, AppColors.heroEnd],
    stops: [0, 0.6, 1],
  );

  /// .site-footer
  static const footer = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.footerStart, AppColors.footerEnd],
  );

  /// .contact-info
  static const contact = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.footerEnd, AppColors.contactEnd],
  );
}

/// Box shadows: --shadow-sm / --shadow / --shadow-lg, plus the primary button glow.
abstract final class AppShadows {
  static const sm = [
    BoxShadow(color: Color(0x146A4E42), blurRadius: 8, offset: Offset(0, 2)),
  ];
  static const md = [
    BoxShadow(color: Color(0x1F6A4E42), blurRadius: 24, offset: Offset(0, 8)),
  ];
  static const lg = [
    BoxShadow(color: Color(0x2E6A4E42), blurRadius: 50, offset: Offset(0, 20)),
  ];
  static const button = [
    BoxShadow(color: Color(0x596A4E42), blurRadius: 14, offset: Offset(0, 4)),
  ];
}

/// Colours used by customer and operations order status badges.
class OrderStatusStyle {
  const OrderStatusStyle(this.background, this.foreground);
  final Color background;
  final Color foreground;

  static const pending = OrderStatusStyle(Color(0xFFFFF1C9), Color(0xFF7A5B00));
  static const processing =
      OrderStatusStyle(Color(0xFFDCECFF), Color(0xFF1B4F91));
  static const completed =
      OrderStatusStyle(Color(0xFFDEF6E8), Color(0xFF1F7647));
  static const cancelled =
      OrderStatusStyle(Color(0xFFFFE2E0), Color(0xFF9A2D25));

  /// Same fallback as statusClass() in orders.php: unknown → pending.
  static OrderStatusStyle of(String status) {
    switch (status.toLowerCase()) {
      case 'processing':
      case 'received':
      case 'preparing':
      case 'out for delivery':
        return processing;
      case 'ready':
      case 'completed':
        return completed;
      case 'cancelled':
        return cancelled;
      default:
        return pending;
    }
  }
}

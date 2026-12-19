import '../services/bakery_service.dart';

class SalesTotals {
  const SalesTotals({required this.revenue, required this.orderCount});

  final double revenue;
  final int orderCount;
}

class SalesSummary {
  const SalesSummary({
    required this.today,
    required this.thisWeek,
    required this.thisMonth,
    required this.activeOrderCount,
    required this.pendingOrderCount,
  });

  final SalesTotals today;
  final SalesTotals thisWeek;
  final SalesTotals thisMonth;
  final int activeOrderCount;
  final int pendingOrderCount;
}

SalesSummary summarizeSales(
  Iterable<BakeryOrder> orders, {
  required DateTime now,
}) {
  final localNow = now.toLocal();
  final todayStart = DateTime(localNow.year, localNow.month, localNow.day);
  final weekStart = todayStart.subtract(Duration(days: todayStart.weekday - 1));
  final monthStart = DateTime(localNow.year, localNow.month);
  var activeOrderCount = 0;
  var pendingOrderCount = 0;

  for (final order in orders) {
    final status = order.status.trim().toLowerCase();
    if (status != 'completed' && !_isExcludedFromSales(status)) {
      activeOrderCount++;
    }
    if (status == 'pending') pendingOrderCount++;
  }

  SalesTotals totalFrom(DateTime start) {
    var revenue = 0.0;
    var orderCount = 0;
    for (final order in orders) {
      if (_isExcludedFromSales(order.status)) continue;
      final createdAt = order.createdAt.toLocal();
      if (createdAt.isBefore(start) || createdAt.isAfter(localNow)) continue;
      revenue += order.total;
      orderCount++;
    }
    return SalesTotals(revenue: revenue, orderCount: orderCount);
  }

  return SalesSummary(
    today: totalFrom(todayStart),
    thisWeek: totalFrom(weekStart),
    thisMonth: totalFrom(monthStart),
    activeOrderCount: activeOrderCount,
    pendingOrderCount: pendingOrderCount,
  );
}

bool _isExcludedFromSales(String status) {
  final normalized = status.trim().toLowerCase().replaceAll(' ', '_');
  return const {
    'cancelled',
    'canceled',
    'rejected',
    'refunded',
    'refund',
    'partially_refunded',
  }.contains(normalized);
}

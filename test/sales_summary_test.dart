import 'package:flutter_test/flutter_test.dart';
import 'package:millies_munchies/services/bakery_service.dart';
import 'package:millies_munchies/utils/sales_summary.dart';

BakeryOrder _order({
  required int id,
  required DateTime createdAt,
  required double total,
  String status = 'Pending',
}) =>
    BakeryOrder(
      id: id,
      status: status,
      total: total,
      customerName: 'Customer',
      createdAt: createdAt,
      items: const [],
      paymentMethod: 'cash',
    );

void main() {
  test('summarizes today, Monday-start week, and month separately', () {
    final summary = summarizeSales(
      [
        _order(
          id: 1,
          createdAt: DateTime(2026, 12, 19, 15),
          total: 250,
        ),
        _order(
          id: 2,
          createdAt: DateTime(2026, 12, 14, 9),
          total: 400,
        ),
        _order(
          id: 3,
          createdAt: DateTime(2026, 12, 7, 9),
          total: 150,
        ),
        _order(
          id: 4,
          createdAt: DateTime(2026, 11, 30, 9),
          total: 900,
        ),
      ],
      now: DateTime(2026, 12, 19, 16),
    );

    expect(summary.today.revenue, 250);
    expect(summary.today.orderCount, 1);
    expect(summary.thisWeek.revenue, 650);
    expect(summary.thisWeek.orderCount, 2);
    expect(summary.thisMonth.revenue, 800);
    expect(summary.thisMonth.orderCount, 3);
    expect(summary.activeOrderCount, 4);
    expect(summary.pendingOrderCount, 4);
  });

  test('excludes cancelled, rejected, and refunded orders', () {
    final summary = summarizeSales(
      [
        _order(
          id: 1,
          createdAt: DateTime(2026, 12, 19, 10),
          total: 100,
          status: 'Completed',
        ),
        _order(
          id: 2,
          createdAt: DateTime(2026, 12, 19, 11),
          total: 200,
          status: 'Cancelled',
        ),
        _order(
          id: 3,
          createdAt: DateTime(2026, 12, 19, 12),
          total: 300,
          status: 'Rejected',
        ),
        _order(
          id: 4,
          createdAt: DateTime(2026, 12, 19, 13),
          total: 400,
          status: 'Refunded',
        ),
      ],
      now: DateTime(2026, 12, 19, 14),
    );

    expect(summary.today.revenue, 100);
    expect(summary.today.orderCount, 1);
    expect(summary.activeOrderCount, 0);
    expect(summary.pendingOrderCount, 0);
  });

  test('does not count orders outside the current period or in the future', () {
    final summary = summarizeSales(
      [
        _order(
          id: 1,
          createdAt: DateTime(2026, 12, 19, 11),
          total: 100,
        ),
        _order(
          id: 2,
          createdAt: DateTime(2026, 12, 19, 13),
          total: 250,
        ),
      ],
      now: DateTime(2026, 12, 19, 12),
    );

    expect(summary.today.revenue, 100);
    expect(summary.today.orderCount, 1);
  });
}

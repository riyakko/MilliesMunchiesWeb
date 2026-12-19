import 'package:flutter_test/flutter_test.dart';
import 'package:millies_munchies/models/checkout_voucher.dart';
import 'package:millies_munchies/services/bakery_service.dart';

void main() {
  test('voucher mapping checks spend and calculates capped discounts', () {
    final percentage = CheckoutVoucher.fromMap({
      'id': 1,
      'code': 'SAVE10',
      'title': 'Ten percent off',
      'discount_type': 'percentage',
      'discount_value': 10,
      'minimum_order_amount': 100,
      'expires_at': null,
    });

    expect(percentage.isEligible(100), isTrue);
    expect(percentage.isEligible(99.99), isFalse);
    expect(percentage.discountFor(250), 25);

    const fixed = CheckoutVoucher(
      id: 2,
      code: 'LESS50',
      title: 'Fixed discount',
      type: CheckoutVoucherType.fixed,
      value: 50,
      minimumOrderAmount: 0,
    );
    expect(fixed.discountFor(30), 30);
  });

  test('free delivery vouchers require delivery and discount only the fee', () {
    final freeDelivery = CheckoutVoucher.fromMap({
      'id': 3,
      'code': 'FREESHIP',
      'title': 'Free delivery',
      'discount_type': 'free_delivery',
      'discount_value': 0,
      'minimum_order_amount': 100,
      'starts_at': '2026-12-01T00:00:00Z',
      'expires_at': null,
    });

    expect(
      freeDelivery.isEligible(
        150,
        deliveryFee: 45,
        fulfillmentMethod: 'delivery',
        now: DateTime.utc(2026, 12, 10),
      ),
      isTrue,
    );
    expect(
      freeDelivery.isEligible(
        150,
        deliveryFee: 45,
        fulfillmentMethod: 'pickup',
        now: DateTime.utc(2026, 12, 10),
      ),
      isFalse,
    );
    expect(freeDelivery.discountFor(150, deliveryFee: 45), 45);
  });

  test('guest orders parse nullable account and applied discount data', () {
    final order = BakeryOrder.fromMap({
      'id': 22,
      'status': 'Pending',
      'user_id': null,
      'customer_name': 'Guest Customer',
      'customer_phone': '+639123456789',
      'customer_email': 'guest@example.com',
      'customer_address': '10 Example Street, Manila',
      'created_at': '2026-12-19T08:00:00Z',
      'payment_method': 'cash',
      'subtotal': 200,
      'discount_amount': 20,
      'delivery_fee': 35,
      'fulfillment_method': 'delivery',
      'delivery_zone_name': 'Central',
      'voucher_code': 'SAVE10',
      'total': 180,
      'order_items': const [],
    });

    expect(order.userId, isNull);
    expect(order.customerEmail, 'guest@example.com');
    expect(order.subtotal, 200);
    expect(order.discountAmount, 20);
    expect(order.deliveryFee, 35);
    expect(order.deliveryZoneName, 'Central');
    expect(order.total, 180);
  });
}

enum CheckoutVoucherType { percentage, fixed, freeDelivery }

class CheckoutVoucher {
  const CheckoutVoucher({
    required this.id,
    required this.code,
    required this.title,
    required this.type,
    required this.value,
    required this.minimumOrderAmount,
    this.description,
    this.expiresAt,
    this.startsAt,
    this.isActive = true,
    this.usageLimit,
    this.perUserLimit = 1,
  });

  final int id;
  final String code;
  final String title;
  final CheckoutVoucherType type;
  final double value;
  final double minimumOrderAmount;
  final String? description;
  final DateTime? expiresAt;
  final DateTime? startsAt;
  final bool isActive;
  final int? usageLimit;
  final int perUserLimit;

  factory CheckoutVoucher.fromMap(Map<String, dynamic> map) {
    final type = switch (map['discount_type']) {
      'percentage' => CheckoutVoucherType.percentage,
      'fixed' => CheckoutVoucherType.fixed,
      'free_delivery' => CheckoutVoucherType.freeDelivery,
      final value => throw FormatException('Unknown voucher type: $value'),
    };
    DateTime? parseDate(Object? value) =>
        value == null ? null : DateTime.parse(value as String).toLocal();
    return CheckoutVoucher(
      id: (map['id'] as num).toInt(),
      code: map['code'] as String,
      title: map['title'] as String,
      type: type,
      value: (map['discount_value'] as num).toDouble(),
      minimumOrderAmount: (map['minimum_order_amount'] as num).toDouble(),
      description: map['description'] as String?,
      expiresAt: parseDate(map['expires_at']),
      startsAt: parseDate(map['starts_at']),
      isActive: map['is_active'] as bool? ?? true,
      usageLimit: (map['usage_limit'] as num?)?.toInt(),
      perUserLimit: (map['per_user_limit'] as num?)?.toInt() ?? 1,
    );
  }

  bool isEligible(
    double subtotal, {
    double deliveryFee = 0,
    String fulfillmentMethod = 'delivery',
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    return subtotal >= minimumOrderAmount &&
        isActive &&
        (startsAt == null || !startsAt!.isAfter(currentTime)) &&
        (expiresAt == null || expiresAt!.isAfter(currentTime)) &&
        (type != CheckoutVoucherType.freeDelivery ||
            (fulfillmentMethod == 'delivery' && deliveryFee > 0));
  }

  double discountFor(double subtotal, {double deliveryFee = 0}) {
    return switch (type) {
      CheckoutVoucherType.percentage =>
        (subtotal * value / 100).clamp(0, subtotal).toDouble(),
      CheckoutVoucherType.fixed => value.clamp(0, subtotal).toDouble(),
      CheckoutVoucherType.freeDelivery => deliveryFee > 0 ? deliveryFee : 0,
    };
  }

  String get discountLabel => switch (type) {
        CheckoutVoucherType.percentage => '${value.toStringAsFixed(0)}% off',
        CheckoutVoucherType.fixed => '₱${value.toStringAsFixed(2)} off',
        CheckoutVoucherType.freeDelivery => 'Free delivery',
      };
}

class DeliveryZone {
  const DeliveryZone({
    required this.id,
    required this.name,
    required this.fee,
    required this.isActive,
    this.description,
  });

  final int id;
  final String name;
  final double fee;
  final bool isActive;
  final String? description;

  factory DeliveryZone.fromMap(Map<String, dynamic> map) => DeliveryZone(
        id: (map['id'] as num).toInt(),
        name: map['name'] as String,
        fee: (map['delivery_fee'] as num).toDouble(),
        isActive: map['is_active'] as bool? ?? true,
        description: map['description'] as String?,
      );
}

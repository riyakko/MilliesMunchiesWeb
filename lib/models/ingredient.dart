class Ingredient {
  const Ingredient({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.minimumQuantity,
    required this.updatedAt,
    this.category,
  });

  final int id;
  final String name;
  final String? category;
  final double quantity;
  final String unit;
  final double minimumQuantity;
  final DateTime updatedAt;

  bool get isOutOfStock => quantity <= 0;
  bool get isLowStock => !isOutOfStock && quantity <= minimumQuantity;

  factory Ingredient.fromMap(Map<String, dynamic> map) => Ingredient(
        id: (map['id'] as num).toInt(),
        name: map['name'] as String,
        category: map['category'] as String?,
        quantity: (map['quantity'] as num).toDouble(),
        unit: map['unit'] as String,
        minimumQuantity: (map['minimum_quantity'] as num).toDouble(),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );
}

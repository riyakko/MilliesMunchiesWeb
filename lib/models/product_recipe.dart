class ProductRecipe {
  const ProductRecipe({
    required this.ingredientId,
    required this.ingredientName,
    required this.quantityPerProduct,
    required this.unit,
  });

  final int ingredientId;
  final String ingredientName;
  final double quantityPerProduct;
  final String unit;

  factory ProductRecipe.fromMap(Map<String, dynamic> map) {
    final ingredient = map['ingredient'] as Map<String, dynamic>?;
    return ProductRecipe(
      ingredientId: (map['ingredient_id'] as num).toInt(),
      ingredientName: ingredient?['name'] as String? ?? 'Ingredient',
      quantityPerProduct: (map['quantity_per_product'] as num).toDouble(),
      unit: ingredient?['unit'] as String? ?? '',
    );
  }
}

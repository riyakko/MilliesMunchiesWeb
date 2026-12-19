import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_controller.dart';
import '../models/ingredient.dart';

final inventoryServiceProvider = Provider<InventoryService?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : InventoryService(client);
});

class InventoryService {
  InventoryService(this._client);

  final SupabaseClient _client;

  Stream<List<Ingredient>> watchIngredients() => _client
      .from('ingredients')
      .stream(primaryKey: ['id'])
      .order('name')
      .map((rows) => rows.map(Ingredient.fromMap).toList());

  Future<List<Ingredient>> fetchIngredients() async {
    final rows = await _client.from('ingredients').select().order('name');
    return rows.map(Ingredient.fromMap).toList();
  }

  Future<List<Map<String, dynamic>>> fetchIngredientMovements(
    int ingredientId,
  ) async {
    final rows = await _client
        .from('ingredient_stock_movements')
        .select('movement_type, quantity_delta, unit, note, created_at')
        .eq('ingredient_id', ingredientId)
        .order('created_at', ascending: false)
        .limit(50);
    return rows.cast<Map<String, dynamic>>();
  }

  Future<void> saveIngredient({
    int? id,
    required String name,
    required String? category,
    required double quantity,
    required String unit,
    required double minimumQuantity,
  }) async {
    await _client.rpc(
      'save_ingredient',
      params: {
        'p_ingredient_id': id,
        'p_name': name.trim(),
        'p_category':
            category?.trim().isEmpty ?? true ? null : category!.trim(),
        'p_quantity': quantity,
        'p_unit': unit.trim(),
        'p_minimum_quantity': minimumQuantity,
      },
    );
  }

  Future<void> adjustQuantity({
    required int id,
    required double amount,
  }) async {
    await _client.rpc(
      'adjust_ingredient_quantity',
      params: {'p_ingredient_id': id, 'p_amount': amount},
    );
  }

  Future<void> deleteIngredient(int id) async {
    await _client.from('ingredients').delete().eq('id', id);
  }
}

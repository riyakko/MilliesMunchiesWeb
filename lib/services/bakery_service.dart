import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_controller.dart';
import '../models/checkout_voucher.dart';
import '../models/delivery_zone.dart';
import '../models/product_recipe.dart';
import '../models/product_review.dart';

final bakeryServiceProvider = Provider<BakeryService?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : BakeryService(client);
});

final customerOrdersStreamProvider =
    StreamProvider.family<List<BakeryOrder>, String>((ref, userId) {
  final service = ref.watch(bakeryServiceProvider);
  if (service == null) {
    return Stream.error(StateError('Online ordering is not configured.'));
  }
  return service.watchCustomerOrders(userId);
});

class MenuProduct {
  const MenuProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    required this.availability,
    this.ingredients = const [],
    this.recipes = const [],
    this.stockQuantity,
    this.imagePath,
  });

  final int id;
  final String name;
  final String description;
  final double price;
  final String category;
  final bool availability;
  final List<String> ingredients;
  final List<ProductRecipe> recipes;
  final int? stockQuantity;
  final String? imagePath;

  factory MenuProduct.fromMap(Map<String, dynamic> map) => MenuProduct(
        id: (map['id'] as num).toInt(),
        name: map['name'] as String,
        description: (map['description'] as String?) ?? '',
        price: (map['price'] as num).toDouble(),
        category: map['category'] as String,
        availability: map['availability'] as bool? ?? false,
        ingredients: ((map['ingredients'] as List<dynamic>?) ?? const [])
            .whereType<String>()
            .toList(),
        recipes: ((map['product_recipes'] as List<dynamic>?) ?? const [])
            .map((recipe) =>
                ProductRecipe.fromMap(recipe as Map<String, dynamic>))
            .toList(),
        stockQuantity: (map['stock_quantity'] as num?)?.toInt(),
        imagePath: map['image_path'] as String?,
      );
}

class BakeryOrder {
  const BakeryOrder({
    required this.id,
    required this.status,
    required this.total,
    required this.customerName,
    required this.createdAt,
    required this.items,
    required this.paymentMethod,
    this.subtotal = 0,
    this.discountAmount = 0,
    this.deliveryFee = 0,
    this.fulfillmentMethod = 'delivery',
    this.deliveryZoneName,
    this.customerPhone,
    this.customerEmail,
    this.customerAddress,
    this.deliveryDate,
    this.deliveryTime,
    this.deliveryNotes,
    this.userId,
    this.voucherCode,
    this.cancellationReason,
    this.cancelledBy,
  });

  final int id;
  final String status;
  final double total;
  final double subtotal;
  final double discountAmount;
  final double deliveryFee;
  final String fulfillmentMethod;
  final String? deliveryZoneName;
  final String customerName;
  final DateTime createdAt;
  final List<OrderLine> items;
  final String paymentMethod;
  final String? customerPhone;
  final String? customerEmail;
  final String? customerAddress;
  final String? deliveryDate;
  final String? deliveryTime;
  final String? deliveryNotes;
  final String? userId;
  final String? voucherCode;
  final String? cancellationReason;
  final String? cancelledBy;

  bool get isGuest => userId == null;

  static final _cancelNotePattern = RegExp(
    r'\n?\[Cancelled by (bakery|customer): (.+?)\]\s*$',
    dotAll: true,
  );

  factory BakeryOrder.fromMap(Map<String, dynamic> map) {
    final rawNotes = map['delivery_notes'] as String?;
    var cleanNotes = rawNotes;
    var reason = map['cancellation_reason'] as String?;
    var by = map['cancelled_by'] as String?;
    if ((reason == null || reason.trim().isEmpty) && rawNotes != null) {
      final match = _cancelNotePattern.firstMatch(rawNotes);
      if (match != null) {
        by = match.group(1) == 'customer' ? 'customer' : 'admin';
        reason = match.group(2)?.trim();
        final stripped = rawNotes.substring(0, match.start).trim();
        cleanNotes = stripped.isEmpty ? null : stripped;
      }
    }
    return BakeryOrder(
      id: (map['id'] as num).toInt(),
      status: map['status'] as String,
      total: (map['total'] as num).toDouble(),
      subtotal:
          ((map['subtotal'] as num?) ?? (map['total'] as num)).toDouble(),
      discountAmount: ((map['discount_amount'] as num?) ?? 0).toDouble(),
      deliveryFee: ((map['delivery_fee'] as num?) ?? 0).toDouble(),
      fulfillmentMethod: map['fulfillment_method'] as String? ?? 'delivery',
      deliveryZoneName: map['delivery_zone_name'] as String?,
      customerName: map['customer_name'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
      paymentMethod: map['payment_method'] as String? ?? 'cash',
      customerPhone: map['customer_phone'] as String?,
      customerEmail: map['customer_email'] as String?,
      customerAddress: map['customer_address'] as String?,
      deliveryDate: map['delivery_date'] as String?,
      deliveryTime: map['delivery_time'] as String?,
      deliveryNotes: cleanNotes,
      userId: map['user_id'] as String?,
      voucherCode: map['voucher_code'] as String?,
      cancellationReason: reason,
      cancelledBy: by,
      items: ((map['order_items'] as List<dynamic>?) ?? const [])
          .map((item) => OrderLine.fromMap(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

class OrderLine {
  const OrderLine({
    required this.name,
    required this.quantity,
    required this.price,
    required this.total,
  });

  final String name;
  final int quantity;
  final double price;
  final double total;

  factory OrderLine.fromMap(Map<String, dynamic> map) => OrderLine(
        name: map['product_name'] as String,
        quantity: (map['quantity'] as num).toInt(),
        price: (map['price'] as num).toDouble(),
        total: (map['line_total'] as num).toDouble(),
      );
}

class BakeryService {
  BakeryService(this._client);

  final SupabaseClient _client;

  Future<List<MenuProduct>> fetchAvailableMenu() async {
    final rows = await _client
        .from('products')
        .select()
        .eq('availability', true)
        .order('created_at', ascending: false);
    return rows.map(MenuProduct.fromMap).toList();
  }

  Future<List<MenuProduct>> fetchManageMenu() async {
    final rows = await _client
        .from('products')
        .select()
        .order('created_at', ascending: false);
    final products = rows.map(MenuProduct.fromMap).toList();
    if (products.isEmpty) return products;
    final recipes = await _client
        .from('product_recipes')
        .select(
          'product_id, ingredient_id, quantity_per_product, ingredient:ingredients(name, unit)',
        )
        .inFilter('product_id', products.map((product) => product.id).toList());
    final recipesByProduct = <int, List<ProductRecipe>>{};
    for (final recipe in recipes) {
      final productId = (recipe['product_id'] as num).toInt();
      recipesByProduct
          .putIfAbsent(productId, () => [])
          .add(ProductRecipe.fromMap(recipe));
    }
    return products
        .map((product) => MenuProduct(
              id: product.id,
              name: product.name,
              description: product.description,
              price: product.price,
              category: product.category,
              availability: product.availability,
              ingredients: product.ingredients,
              recipes: recipesByProduct[product.id] ?? const [],
              stockQuantity: product.stockQuantity,
              imagePath: product.imagePath,
            ))
        .toList();
  }

  Future<List<Map<String, dynamic>>> fetchCategories() async {
    final rows = await _client
        .from('categories')
        .select('name, label')
        .order('sort_order');
    return rows.cast<Map<String, dynamic>>();
  }

  Future<List<String>> fetchCookieFlavors() async {
    final rows = await _client
        .from('cookie_flavors')
        .select('name')
        .eq('available', true)
        .order('sort_order');
    return rows.map((row) => row['name'] as String).toList();
  }

  Future<Map<String, List<ProductRecipe>>> fetchCookieFlavorRecipes() async {
    final rows = await _client.from('cookie_flavor_recipes').select(
          'flavor_name, ingredient_id, quantity_per_product:quantity_per_cookie, ingredient:ingredients(name, unit)',
        );
    final recipes = <String, List<ProductRecipe>>{};
    for (final row in rows) {
      final flavor = row['flavor_name'] as String;
      recipes.putIfAbsent(flavor, () => []).add(ProductRecipe.fromMap(row));
    }
    return recipes;
  }

  Future<List<String>> fetchDeliverySlots() async {
    final rows = await _client
        .from('delivery_slots')
        .select('label')
        .order('sort_order');
    return rows.map((row) => row['label'] as String).toList();
  }

  Stream<List<DeliveryZone>> watchDeliveryZones() => _client
      .from('delivery_zones')
      .stream(primaryKey: ['id'])
      .order('sort_order')
      .map((rows) => rows
          .where((row) => row['is_active'] as bool? ?? false)
          .map(DeliveryZone.fromMap)
          .toList());

  Future<List<DeliveryZone>> fetchDeliveryZones({
    bool includeInactive = false,
  }) async {
    var query = _client.from('delivery_zones').select();
    if (!includeInactive) query = query.eq('is_active', true);
    final rows = await query.order('sort_order').order('name');
    return rows.map(DeliveryZone.fromMap).toList();
  }

  Future<void> saveDeliveryZone({
    int? id,
    required String name,
    required String? description,
    required double fee,
    required bool isActive,
  }) async {
    final values = <String, dynamic>{
      'name': name.trim(),
      'description':
          description?.trim().isEmpty ?? true ? null : description!.trim(),
      'delivery_fee': fee,
      'is_active': isActive,
    };
    if (id == null) {
      await _client.from('delivery_zones').insert(values);
    } else {
      await _client.from('delivery_zones').update(values).eq('id', id);
    }
  }

  Future<void> updatePickupInstructions(String instructions) async {
    await _client.from('delivery_settings').upsert({
      'id': 1,
      'pickup_instructions': instructions.trim(),
    });
  }

  Future<String> fetchPickupInstructions() async {
    final row = await _client
        .from('delivery_settings')
        .select('pickup_instructions')
        .eq('id', 1)
        .single();
    return row['pickup_instructions'] as String;
  }

  Future<List<CheckoutVoucher>> fetchEligibleVouchers(
    double subtotal, {
    String fulfillmentMethod = 'delivery',
    int? deliveryZoneId,
  }) async {
    final rows = await _client.rpc<List<dynamic>>(
      'checkout_vouchers',
      params: {
        'p_subtotal': subtotal,
        'p_fulfillment_method': fulfillmentMethod,
        'p_delivery_zone_id': deliveryZoneId,
      },
    );
    return rows
        .map((row) => CheckoutVoucher.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<CheckoutVoucher>> fetchManagedVouchers() async {
    final rows = await _client
        .from('vouchers')
        .select()
        .order('created_at', ascending: false);
    return rows.map(CheckoutVoucher.fromMap).toList();
  }

  Future<Map<int, int>> fetchVoucherRedemptionCounts() async {
    final rows = await _client.rpc<List<dynamic>>('admin_voucher_usage');
    final counts = <int, int>{};
    for (final row in rows) {
      final result = row as Map<String, dynamic>;
      final id = (result['voucher_id'] as num).toInt();
      counts[id] = (result['redemption_count'] as num).toInt();
    }
    return counts;
  }

  Future<void> saveVoucher({
    int? id,
    required String code,
    required String title,
    required String? description,
    required CheckoutVoucherType type,
    required double value,
    required double minimumOrderAmount,
    required DateTime startsAt,
    required DateTime? expiresAt,
    required bool isActive,
    required int? usageLimit,
    required int perUserLimit,
  }) async {
    final values = <String, dynamic>{
      'code': code.trim().toUpperCase(),
      'title': title.trim(),
      'description':
          description?.trim().isEmpty ?? true ? null : description!.trim(),
      'discount_type': switch (type) {
        CheckoutVoucherType.percentage => 'percentage',
        CheckoutVoucherType.fixed => 'fixed',
        CheckoutVoucherType.freeDelivery => 'free_delivery',
      },
      'discount_value': value,
      'minimum_order_amount': minimumOrderAmount,
      'starts_at': startsAt.toUtc().toIso8601String(),
      'expires_at': expiresAt?.toUtc().toIso8601String(),
      'is_active': isActive,
      'usage_limit': usageLimit,
      'per_user_limit': perUserLimit,
    };
    if (id == null) {
      await _client.from('vouchers').insert(values);
    } else {
      await _client.from('vouchers').update(values).eq('id', id);
    }
  }

  String? resolveProductImage(String? imagePath) {
    if (imagePath == null || imagePath.trim().isEmpty) return null;
    final path = imagePath.trim();
    if (Uri.tryParse(path)?.hasScheme ?? false) return path;
    return _client.storage.from('product-images').getPublicUrl(path);
  }

  Future<int> saveProduct({
    int? id,
    required String name,
    required String description,
    required double price,
    required String category,
    required String? imagePath,
    required bool availability,
    List<String> ingredients = const [],
    int? stockQuantity,
  }) async {
    final values = <String, dynamic>{
      'name': name.trim(),
      'description': description.trim(),
      'price': price,
      'category': category,
      'image_path':
          imagePath?.trim().isEmpty ?? true ? null : imagePath!.trim(),
      'availability': availability,
      'ingredients': ingredients
          .map((ingredient) => ingredient.trim())
          .where((ingredient) => ingredient.isNotEmpty)
          .toList(),
      'stock_quantity': stockQuantity,
    };
    if (id == null) {
      final row =
          await _client.from('products').insert(values).select('id').single();
      return (row['id'] as num).toInt();
    } else {
      await _client.from('products').update(values).eq('id', id);
      return id;
    }
  }

  Future<void> saveProductRecipes(
    int productId,
    List<({int ingredientId, double quantityPerProduct})> recipes,
  ) async {
    await _client.rpc(
      'save_product_recipes',
      params: {
        'p_product_id': productId,
        'p_recipes': [
          for (final recipe in recipes)
            {
              'ingredient_id': recipe.ingredientId,
              'quantity_per_product': recipe.quantityPerProduct,
            },
        ],
      },
    );
  }

  Future<void> saveCookieFlavorRecipes(
    String flavorName,
    List<({int ingredientId, double quantityPerProduct})> recipes,
  ) async {
    await _client.rpc(
      'save_cookie_flavor_recipes',
      params: {
        'p_flavor_name': flavorName,
        'p_recipes': [
          for (final recipe in recipes)
            {
              'ingredient_id': recipe.ingredientId,
              'quantity_per_product': recipe.quantityPerProduct,
            },
        ],
      },
    );
  }

  Future<List<ProductReview>> fetchProductReviews(int productId) async {
    final rows = await _client.rpc<List<dynamic>>(
      'get_product_reviews',
      params: {'p_product_id': productId, 'p_limit': 30},
    );
    return rows
        .map((row) => ProductReview.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveProductReview({
    required int productId,
    required int rating,
    required String comment,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('Sign in to leave a review.');
    await _client.from('reviews').upsert(
      {
        'product_id': productId,
        'user_id': userId,
        'rating': rating,
        'comment': comment.trim(),
      },
      onConflict: 'product_id,user_id',
    );
  }

  Future<void> deleteProduct(int id) async {
    await _client.from('products').delete().eq('id', id);
  }

  Future<void> updateStock({
    required int id,
    required int quantity,
    required bool availability,
  }) async {
    await _client.from('products').update({
      'stock_quantity': quantity,
      'availability': availability,
    }).eq('id', id);
  }

  Future<void> updateAvailability(int id, bool availability) async {
    await _client
        .from('products')
        .update({'availability': availability}).eq('id', id);
  }

  Future<List<BakeryOrder>> fetchOrders({
    bool mineOnly = false,
    bool activeOnly = false,
  }) async {
    final userId = mineOnly ? _client.auth.currentUser?.id : null;
    if (mineOnly) {
      if (userId == null) throw StateError('Sign in to view your orders.');
    }
    final query = _client.from('orders').select('*, order_items(*)');
    final filteredQuery = mineOnly ? query.eq('user_id', userId!) : query;
    final statusQuery = activeOnly
        ? filteredQuery.not('status', 'in', '(Completed,Cancelled)')
        : filteredQuery;
    final rows = await statusQuery.order('created_at', ascending: false);
    return rows.map(BakeryOrder.fromMap).toList();
  }

  Stream<List<BakeryOrder>> watchOrders() => _client
      .from('orders')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: false)
      .asyncMap(_attachOrderItems);

  Stream<List<BakeryOrder>> watchCustomerOrders(String userId) => _client
      .from('orders')
      .stream(primaryKey: ['id'])
      .eq('user_id', userId)
      .order('created_at', ascending: false)
      .asyncMap(_attachOrderItems);

  Future<List<BakeryOrder>> _attachOrderItems(
    List<Map<String, dynamic>> rows,
  ) async {
    final orderIds = rows.map((row) => (row['id'] as num).toInt()).toList();
    final itemRows = orderIds.isEmpty
        ? <Map<String, dynamic>>[]
        : await _client
            .from('order_items')
            .select()
            .inFilter('order_id', orderIds);
    final itemsByOrder = <int, List<Map<String, dynamic>>>{};
    for (final item in itemRows) {
      final orderId = (item['order_id'] as num).toInt();
      itemsByOrder.putIfAbsent(orderId, () => []).add(item);
    }
    return rows.map((row) {
      final id = (row['id'] as num).toInt();
      return BakeryOrder.fromMap({
        ...row,
        'order_items': itemsByOrder[id] ?? const [],
      });
    }).toList();
  }

  Future<void> updateOrderStatus(
    int id,
    String status, {
    String? cancellationReason,
    String? cancelledBy,
  }) async {
    final trimmedReason = cancellationReason?.trim();
    final payload = <String, dynamic>{'status': status};
    if (status == 'Cancelled' &&
        trimmedReason != null &&
        trimmedReason.isNotEmpty) {
      payload['cancellation_reason'] = trimmedReason;
      payload['cancelled_by'] = cancelledBy ?? 'admin';
      payload['cancelled_at'] = DateTime.now().toUtc().toIso8601String();
    }
    try {
      await _client.from('orders').update(payload).eq('id', id);
    } on PostgrestException catch (error) {
      // Fallback when the cancellation_reason migration hasn't been applied yet:
      // update only `status` (which existing RLS/column grants allow).
      final msg = error.message.toLowerCase();
      if (payload.length > 1 &&
          (msg.contains('cancellation_reason') ||
              msg.contains('cancelled_by') ||
              msg.contains('permission') ||
              error.code == '42703' ||
              error.code == '42501' ||
              error.code == 'PGRST204')) {
        await _client.from('orders').update({'status': status}).eq('id', id);
        return;
      }
      rethrow;
    }
  }

  Future<void> cancelOrderByCustomer(int id, {required String reason}) async {
    try {
      await _client.rpc<void>(
        'cancel_customer_order',
        params: {
          'p_order_id': id,
          'p_reason': reason.trim(),
        },
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.toLowerCase().contains('cancel_customer_order')) {
        throw Exception(
          'Self-cancel needs the latest database migration. Please message the bakery to cancel Order #$id.',
        );
      }
      rethrow;
    }
  }

  Future<int> appendIngredientToCategoryProducts({
    required String category,
    required String ingredientName,
  }) async {
    final trimmedCategory = category.trim();
    final trimmedIngredient = ingredientName.trim();
    if (trimmedCategory.isEmpty || trimmedIngredient.isEmpty) return 0;

    final rows = await _client
        .from('products')
        .select('id, category, ingredients');
    var updated = 0;
    for (final row in rows) {
      final prodCategory = (row['category'] as String? ?? '').trim();
      if (prodCategory.toLowerCase() != trimmedCategory.toLowerCase()) continue;
      final existing = (row['ingredients'] as List<dynamic>? ?? const [])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final alreadyPresent = existing.any(
        (e) => e.toLowerCase() == trimmedIngredient.toLowerCase(),
      );
      if (alreadyPresent) continue;
      existing.add(trimmedIngredient);
      await _client
          .from('products')
          .update({'ingredients': existing})
          .eq('id', (row['id'] as num).toInt());
      updated++;
    }
    return updated;
  }

  Future<BakeryOrder?> lookupGuestOrder({
    required int orderId,
    required String contact,
  }) async {
    try {
      final result = await _client.rpc<dynamic>(
        'lookup_guest_order',
        params: {
          'p_order_id': orderId,
          'p_contact': contact.trim(),
        },
      );
      if (result == null) return null;
      return BakeryOrder.fromMap(Map<String, dynamic>.from(result as Map));
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' ||
          error.message.toLowerCase().contains('lookup_guest_order')) {
        return null;
      }
      rethrow;
    }
  }

  Future<int> placeOrder({
    required List<Map<String, dynamic>> items,
    required List<Map<String, dynamic>> customBoxes,
    required String customerName,
    required String customerPhone,
    required String customerAddress,
    required String deliveryDate,
    required String deliveryTime,
    required String paymentMethod,
    String? customerEmail,
    String? deliveryNotes,
    String? voucherCode,
    String fulfillmentMethod = 'delivery',
    int? deliveryZoneId,
  }) async {
    final orderId = await _client.rpc<int>(
      'place_order_checkout',
      params: {
        'p_items': items,
        'p_custom_boxes': customBoxes,
        'p_customer_name': customerName.trim(),
        'p_customer_phone': customerPhone.trim(),
        'p_customer_address': customerAddress,
        'p_delivery_date': deliveryDate,
        'p_delivery_time': deliveryTime,
        'p_delivery_notes': deliveryNotes?.trim(),
        'p_payment_method': paymentMethod,
        'p_payment_screenshot_path': null,
        'p_customer_email': customerEmail?.trim(),
        'p_voucher_code': voucherCode,
        'p_fulfillment_method': fulfillmentMethod,
        'p_delivery_zone_id': deliveryZoneId,
      },
    );
    return orderId;
  }

  Future<Map<String, dynamic>> fetchAdminMetrics() async {
    final data =
        await _client.rpc<Map<String, dynamic>>('admin_dashboard_metrics');
    return data;
  }
}

String friendlyServiceError(Object error) {
  if (error is PostgrestException) {
    final message = error.message.toLowerCase();
    if (message.contains('not available') || message.contains('unavailable')) {
      return 'That item is no longer available. Please refresh the menu.';
    }
    if (message.contains('stock')) {
      if (message.contains('ingredient')) {
        return 'There is not enough ingredient stock to accept this order. Restock the recipe ingredients and try again.';
      }
      return 'One or more items no longer have enough stock. Please update your basket and try again.';
    }
    if (message.contains('address')) {
      return 'Please provide a complete delivery address before placing your order.';
    }
    if (message.contains('delivery time') ||
        message.contains('delivery date')) {
      return 'Please choose a valid delivery date and time.';
    }
    if (message.contains('delivery area')) {
      return 'That delivery area is no longer available. Choose another area or select pickup.';
    }
    if (message.contains('mobile number') && message.contains('voucher')) {
      return 'This mobile number has already used this voucher the maximum number of times.';
    }
    if (message.contains('voucher')) {
      return 'That voucher is not eligible for this order. Review its requirements and try again.';
    }
    if (message.contains('replacement ingredient')) {
      return 'Create a replacement ingredient to change units after stock or recipe history exists.';
    }
    if (message.contains('foreign key')) {
      return 'This ingredient is still linked to a recipe. Remove that recipe link before deleting it.';
    }
    if (message.contains('permission') ||
        message.contains('row-level security')) {
      return 'Your account doesn’t have permission to make that change.';
    }
    if (message.contains('duplicate key') || message.contains('unique')) {
      return 'That username or item already exists.';
    }
  }
  if (error.toString().toLowerCase().contains('socketexception') ||
      error.toString().toLowerCase().contains('network')) {
    return 'We couldn’t connect to the bakery. Check your internet connection and try again.';
  }
  return 'We couldn’t complete that request. Please try again.';
}

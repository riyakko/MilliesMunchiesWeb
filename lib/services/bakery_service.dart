import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/auth_controller.dart';

final bakeryServiceProvider = Provider<BakeryService?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : BakeryService(client);
});

class MenuProduct {
  const MenuProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.price,
    required this.category,
    required this.availability,
    this.stockQuantity,
    this.imagePath,
  });

  final int id;
  final String name;
  final String description;
  final double price;
  final String category;
  final bool availability;
  final int? stockQuantity;
  final String? imagePath;

  factory MenuProduct.fromMap(Map<String, dynamic> map) => MenuProduct(
        id: (map['id'] as num).toInt(),
        name: map['name'] as String,
        description: (map['description'] as String?) ?? '',
        price: (map['price'] as num).toDouble(),
        category: map['category'] as String,
        availability: map['availability'] as bool? ?? false,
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
    this.customerPhone,
    this.customerAddress,
    this.deliveryDate,
    this.deliveryTime,
  });

  final int id;
  final String status;
  final double total;
  final String customerName;
  final DateTime createdAt;
  final List<OrderLine> items;
  final String paymentMethod;
  final String? customerPhone;
  final String? customerAddress;
  final String? deliveryDate;
  final String? deliveryTime;

  factory BakeryOrder.fromMap(Map<String, dynamic> map) => BakeryOrder(
        id: (map['id'] as num).toInt(),
        status: map['status'] as String,
        total: (map['total'] as num).toDouble(),
        customerName: map['customer_name'] as String,
        createdAt: DateTime.parse(map['created_at'] as String),
        paymentMethod: map['payment_method'] as String? ?? 'cash',
        customerPhone: map['customer_phone'] as String?,
        customerAddress: map['customer_address'] as String?,
        deliveryDate: map['delivery_date'] as String?,
        deliveryTime: map['delivery_time'] as String?,
        items: ((map['order_items'] as List<dynamic>?) ?? const [])
            .map((item) => OrderLine.fromMap(item as Map<String, dynamic>))
            .toList(),
      );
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
    return rows.map(MenuProduct.fromMap).toList();
  }

  Future<List<Map<String, dynamic>>> fetchCategories() async {
    final rows = await _client
        .from('categories')
        .select('name, label')
        .order('sort_order');
    return rows.cast<Map<String, dynamic>>();
  }

  Future<List<String>> fetchDeliverySlots() async {
    final rows = await _client
        .from('delivery_slots')
        .select('label')
        .order('sort_order');
    return rows.map((row) => row['label'] as String).toList();
  }

  String? resolveProductImage(String? imagePath) {
    if (imagePath == null || imagePath.trim().isEmpty) return null;
    final path = imagePath.trim();
    if (Uri.tryParse(path)?.hasScheme ?? false) return path;
    return _client.storage.from('product-images').getPublicUrl(path);
  }

  Future<void> saveProduct({
    int? id,
    required String name,
    required String description,
    required double price,
    required String category,
    required String? imagePath,
    required bool availability,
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
      'stock_quantity': stockQuantity,
    };
    if (id == null) {
      await _client.from('products').insert(values);
    } else {
      await _client.from('products').update(values).eq('id', id);
    }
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

  Future<void> updateOrderStatus(int id, String status) async {
    await _client.from('orders').update({'status': status}).eq('id', id);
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
  }) async {
    final orderId = await _client.rpc<int>(
      'place_order',
      params: {
        'p_items': items,
        'p_custom_boxes': customBoxes,
        'p_customer_name': customerName.trim(),
        'p_customer_phone': customerPhone.trim(),
        'p_customer_address': customerAddress,
        'p_delivery_date': deliveryDate,
        'p_delivery_time': deliveryTime,
        'p_delivery_notes': null,
        'p_payment_method': paymentMethod,
        'p_payment_screenshot_path': null,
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
      return 'One or more items no longer have enough stock. Please update your basket and try again.';
    }
    if (message.contains('address')) {
      return 'Please provide a complete delivery address before placing your order.';
    }
    if (message.contains('delivery time') ||
        message.contains('delivery date')) {
      return 'Please choose a valid delivery date and time.';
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

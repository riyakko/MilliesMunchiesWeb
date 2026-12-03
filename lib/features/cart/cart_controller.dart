import 'package:flutter_riverpod/flutter_riverpod.dart';

final cartControllerProvider =
    NotifierProvider<CartController, Map<String, CartLine>>(CartController.new);

class CartLine {
  const CartLine({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.image,
    required this.quantity,
    this.boxSize,
    this.flavors = const [],
  });

  final String id;
  final String name;
  final String description;
  final String category;
  final double price;
  final String image;
  final int quantity;
  final int? boxSize;
  final List<String> flavors;

  CartLine withQuantity(int value) => CartLine(
        id: id,
        name: name,
        description: description,
        category: category,
        price: price,
        image: image,
        quantity: value,
        boxSize: boxSize,
        flavors: flavors,
      );
}

class CartController extends Notifier<Map<String, CartLine>> {
  @override
  Map<String, CartLine> build() => const {};

  void add(CartLine line) {
    final existing = state[line.id];
    state = {
      ...state,
      line.id: line.withQuantity((existing?.quantity ?? 0) + 1),
    };
  }

  void changeQuantity(String id, int change) {
    final line = state[id];
    if (line == null) return;
    final quantity = line.quantity + change;
    if (quantity <= 0) {
      final next = Map<String, CartLine>.of(state)..remove(id);
      state = next;
      return;
    }
    state = {...state, id: line.withQuantity(quantity)};
  }

  void clear() => state = const {};
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:millies_munchies/features/cart/cart_controller.dart';

void main() {
  test('cart increments quantities and removes zero-count lines', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(cartControllerProvider.notifier);
    const cookie = CartLine(
      id: 'cookie-1',
      name: 'Chocolate cookie',
      description: '',
      category: 'Cookies',
      price: 45,
      image: '',
      quantity: 1,
    );

    controller.add(cookie);
    controller.add(cookie);
    expect(container.read(cartControllerProvider)['cookie-1']?.quantity, 2);

    controller.changeQuantity('cookie-1', -2);
    expect(container.read(cartControllerProvider), isEmpty);
  });
}

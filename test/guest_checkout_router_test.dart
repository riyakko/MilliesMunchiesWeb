import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:millies_munchies/features/auth/auth_controller.dart';
import 'package:millies_munchies/features/cart/cart_controller.dart';
import 'package:millies_munchies/router/app_router.dart';
import 'package:millies_munchies/screens/checkout_screen.dart';
import 'package:millies_munchies/services/bakery_service.dart';

void main() {
  testWidgets('guests can reach checkout without being sent to login', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_GuestAuthController.new),
        bakeryServiceProvider.overrideWithValue(null),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    container.read(cartControllerProvider.notifier).add(
          const CartLine(
            id: 'guest-test-item',
            name: 'Test pastry',
            description: '',
            category: 'Cookies',
            price: 45,
            image: '',
            quantity: 1,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    router.go('/checkout');
    await tester.pumpAndSettle();

    expect(find.text('Payment & Delivery'), findsOneWidget);
    expect(find.text('Customer details'), findsOneWidget);

    final guestVoucherPrompt = find.text(
      'Create an account or log in to unlock checkout vouchers.',
    );
    await tester.scrollUntilVisible(
      guestVoucherPrompt,
      300,
      scrollable: find
          .descendant(
            of: find.byType(CheckoutScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(guestVoucherPrompt, findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(
      container.read(cartControllerProvider).containsKey('guest-test-item'),
      isTrue,
    );
  });
}

class _GuestAuthController extends AuthController {
  @override
  AuthSessionState build() => const AuthSessionState();
}

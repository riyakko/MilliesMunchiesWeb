import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:millies_munchies/screens/storefront_home_screen.dart';
import 'package:millies_munchies/theme/app_theme.dart';

void main() {
  testWidgets('renders desktop layout without layout exceptions',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const StorefrontHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('filters treats by category and updates the cart subtotal',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const StorefrontHomeScreen(),
        ),
      ),
    );

    expect(find.text('Our Freshly Baked Menu'), findsOneWidget);
    expect(find.text('COLOURS'), findsNothing);
    expect(find.text('PRODUCT CARD'), findsNothing);

    await tester.ensureVisible(find.text('Our Freshly Baked Menu'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('category-scroll')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('🍪 Cookies'));
    await tester.pumpAndSettle();

    expect(find.text('Double Chocolate Cookie'), findsOneWidget);
    expect(find.text('Blueberry Streusel Muffin'), findsNothing);

    await tester.ensureVisible(find.text('Double Chocolate Cookie'));
    await tester.pumpAndSettle();
    final productCard = find.ancestor(
      of: find.text('Double Chocolate Cookie'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: productCard, matching: find.text('+ Add')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open cart'));
    await tester.pumpAndSettle();

    expect(find.text('Your Basket'), findsOneWidget);
    final subtotalRow = find
        .ancestor(
          of: find.text('Subtotal'),
          matching: find.byType(Row),
        )
        .first;
    expect(
      find.descendant(of: subtotalRow, matching: find.text('₱45')),
      findsOneWidget,
    );
  });
}

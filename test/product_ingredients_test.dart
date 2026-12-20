import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:millies_munchies/services/bakery_service.dart';
import 'package:millies_munchies/screens/storefront_home_screen.dart';
import 'package:millies_munchies/theme/app_theme.dart';

void main() {
  testWidgets(
    'ingredient details expand on mobile and web without intercepting Add',
    (tester) async {
      for (final size in [const Size(390, 844), const Size(1280, 900)]) {
        await tester.pumpWidget(const SizedBox.shrink());
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [bakeryServiceProvider.overrideWithValue(null)],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const StorefrontHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Double Chocolate Cookie'));
        await tester.pumpAndSettle();

        final productCard = find.ancestor(
          of: find.text('Double Chocolate Cookie'),
          matching: find.byType(Card),
        );
        final productTitle = find.descendant(
          of: productCard,
          matching: find.text('Double Chocolate Cookie'),
        );
        await tester.ensureVisible(productTitle);
        await tester.pumpAndSettle();
        await tester.tap(productTitle);
        await tester.pumpAndSettle();
        expect(
          find.text('Ingredients not listed'),
          findsOneWidget,
        );

        // Add right inside the Product Detail Modal and confirm it stays open.
        await tester.tap(find.text('+ Add').last);
        await tester.pumpAndSettle();
        expect(
          find.text('Ingredients not listed'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    },
  );
}

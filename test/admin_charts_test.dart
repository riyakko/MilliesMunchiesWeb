import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:millies_munchies/screens/admin_dashboard_panel.dart';
import 'package:millies_munchies/theme/app_theme.dart';
import 'package:millies_munchies/widgets/animated_bar_chart.dart';
import 'package:millies_munchies/widgets/budget_donut.dart';

void main() {
  testWidgets('BudgetDonut and AnimatedBarChart render & resize cleanly on mobile',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: AdminDashboardPanel()),
        ),
      ),
    );
    await tester.pump();
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: BudgetDonut(
                    title: 'Orders by status',
                    slices: [
                      BudgetDonutSlice(
                          label: 'Completed', value: 1, color: Colors.brown),
                      BudgetDonutSlice(
                          label: 'Pending', value: 7, color: Colors.blue),
                    ],
                  ),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    height: 250,
                    child: AnimatedBarChart(
                      items: const [
                        AnimatedBarItem(
                            id: 'jul',
                            label: 'Jul',
                            value: 0,
                            color: Colors.amber),
                        AnimatedBarItem(
                            id: 'dec',
                            label: 'Dec',
                            value: 1,
                            color: Colors.amber),
                      ],
                      formatValue: (v) => '${v.round()} orders',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

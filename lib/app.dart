import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router/app_router.dart';
import 'theme/theme.dart';
import 'widgets/order_status_notification_listener.dart';

class MilliesApp extends ConsumerWidget {
  const MilliesApp({super.key});

  static final ThemeData _lightTheme = AppTheme.light();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: "Millie's Munchies – Artisan Baked Goods",
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => OrderStatusNotificationListener(
        child: child ?? const SizedBox.shrink(),
      ),
    );
  }
}

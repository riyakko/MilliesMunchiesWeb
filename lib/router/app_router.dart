import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/auth_screen.dart';
import '../features/auth/reset_password_screen.dart';
import '../screens/checkout_screen.dart';
import '../screens/customer_orders_screen.dart';
import '../screens/customer_settings_screen.dart';
import '../screens/guest_order_tracker_screen.dart';
import '../screens/operations_screen.dart';
import '../screens/storefront_home_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) => refreshNotifier.value++);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      if (auth.isLoading) return null;

      final location = state.matchedLocation;
      if (auth.isPasswordRecovery && location != '/reset-password') {
        return '/reset-password';
      }

      final isAuthRoute = location == '/login' || location == '/signup';
      if (location == '/reset-password') {
        return null;
      }
      final isStaffRoute = location.startsWith('/staff');
      final isAdminRoute = location.startsWith('/admin');
      final isOperationsRoute = isStaffRoute || isAdminRoute;
      final isPrivateCustomerRoute =
          const {'/orders', '/settings'}.contains(location);
      final isCustomerRoute = isPrivateCustomerRoute || location == '/checkout';

      if (!auth.isAuthenticated &&
          (isOperationsRoute || isPrivateCustomerRoute)) {
        return '/login?redirect=${Uri.encodeComponent(location)}';
      }

      if (auth.isAuthenticated && isAuthRoute) {
        if (auth.profile?.isAdmin ?? false) return '/admin';
        if (auth.profile?.isStaffOrAdmin ?? false) return '/staff/orders';
        return '/';
      }

      if (isAdminRoute && !(auth.profile?.isAdmin ?? false)) {
        return '/';
      }

      if (isStaffRoute && !(auth.profile?.isStaffOrAdmin ?? false)) {
        return '/';
      }

      if (isCustomerRoute && !auth.isCustomer) {
        return (auth.profile?.isAdmin ?? false) ? '/admin' : '/staff/orders';
      }

      if (isOperationsRoute && auth.isCustomer) {
        return '/';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const StorefrontHomeScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => AuthScreen(
          initialSignUp: false,
          redirectTo: state.uri.queryParameters['redirect'],
        ),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => AuthScreen(
          initialSignUp: true,
          redirectTo: state.uri.queryParameters['redirect'],
        ),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const CustomerOrdersScreen(),
      ),
      GoRoute(
        path: '/track-order',
        builder: (context, state) => GuestOrderTrackerScreen(
          initialOrderId: int.tryParse(state.uri.queryParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/checkout',
        builder: (context, state) => const CheckoutScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const CustomerSettingsScreen(),
      ),
      GoRoute(
        path: '/staff/orders',
        builder: (context, state) =>
            const OperationsScreen(initialTab: OperationsTab.orders),
      ),
      GoRoute(
        path: '/staff/stock',
        builder: (context, state) =>
            const OperationsScreen(initialTab: OperationsTab.stock),
      ),
      GoRoute(
        path: '/staff/menu',
        redirect: (context, state) => '/staff/stock',
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) =>
            const OperationsScreen(initialTab: OperationsTab.dashboard),
      ),
      GoRoute(
        path: '/admin/inventory',
        builder: (context, state) =>
            const OperationsScreen(initialTab: OperationsTab.inventory),
      ),
      GoRoute(
        path: '/admin/vouchers',
        builder: (context, state) =>
            const OperationsScreen(initialTab: OperationsTab.vouchers),
      ),
      GoRoute(
        path: '/admin/delivery',
        builder: (context, state) =>
            const OperationsScreen(initialTab: OperationsTab.delivery),
      ),
    ],
  );
});

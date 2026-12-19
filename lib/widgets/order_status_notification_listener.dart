import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_controller.dart';
import '../services/bakery_service.dart';

class OrderStatusNotificationListener extends ConsumerStatefulWidget {
  const OrderStatusNotificationListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OrderStatusNotificationListener> createState() =>
      _OrderStatusNotificationListenerState();
}

class _OrderStatusNotificationListenerState
    extends ConsumerState<OrderStatusNotificationListener> {
  final Map<int, String> _knownStatuses = {};
  String? _watchedUserId;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final userId = auth.isCustomer ? auth.user?.id : null;
    if (_watchedUserId != userId) {
      _knownStatuses.clear();
      _watchedUserId = userId;
    }

    if (userId != null) {
      ref.listen<AsyncValue<List<BakeryOrder>>>(
        customerOrdersStreamProvider(userId),
        (_, next) {
          final orders = next.asData?.value;
          if (orders == null) return;
          for (final order in orders) {
            final previousStatus = _knownStatuses[order.id];
            if (previousStatus != null && previousStatus != order.status) {
              ScaffoldMessenger.maybeOf(context)
                ?..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      'Order #${order.id} is now ${order.status.toLowerCase()}.',
                    ),
                  ),
                );
            }
            _knownStatuses[order.id] = order.status;
          }
        },
      );
    }
    return widget.child;
  }
}

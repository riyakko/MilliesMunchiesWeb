import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../widgets/content_container.dart';
import '../widgets/status_pill.dart';

class CustomerOrdersScreen extends ConsumerStatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  ConsumerState<CustomerOrdersScreen> createState() =>
      _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends ConsumerState<CustomerOrdersScreen> {
  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authControllerProvider).user?.id;
    if (userId == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final ordersAsync = ref.watch(customerOrdersStreamProvider(userId));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to menu',
          onPressed: () => context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('My Orders'),
        actions: [
          IconButton(
            tooltip: 'Refresh orders',
            onPressed: () => _refreshOrders(userId),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ContentContainer(
        maxWidth: 900,
        child: ordersAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _MessageState(
            icon: Icons.cloud_off_outlined,
            message: friendlyServiceError(error),
            action: () => _refreshOrders(userId),
          ),
          data: (orders) => orders.isEmpty
              ? _MessageState(
                  icon: Icons.bakery_dining_outlined,
                  message: 'No orders just yet. Your next favorite is waiting.',
                  action: () => context.go('/'),
                  actionLabel: 'Browse the menu',
                )
              : RefreshIndicator(
                  onRefresh: () => _refreshOrders(userId),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    itemCount: orders.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (context, index) =>
                        _OrderCard(order: orders[index]),
                  ),
                ),
        ),
      ),
    );
  }

  Future<void> _refreshOrders(String userId) async {
    final provider = customerOrdersStreamProvider(userId);
    ref.invalidate(provider);
    try {
      await ref.read(provider.future);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyServiceError(error))),
        );
      }
    }
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final BakeryOrder order;

  @override
  Widget build(BuildContext context) {
    final date =
        DateFormat('MMM d, yyyy · h:mm a').format(order.createdAt.toLocal());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                Text('Order #${order.id}',
                    style: Theme.of(context).textTheme.titleMedium),
                StatusPill(order.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(date, style: AppText.muted),
            const Divider(height: AppSpacing.xl),
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(child: Text('${item.quantity} × ${item.name}')),
                    Text(_money(item.total)),
                  ],
                ),
              ),
            if (order.deliveryDate != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '${order.fulfillmentMethod == 'pickup' ? 'Pickup' : 'Delivery'}${order.deliveryZoneName == null ? '' : ' · ${order.deliveryZoneName}'}: ${order.deliveryDate}${order.deliveryTime == null ? '' : ' · ${order.deliveryTime}'}',
                style: AppText.muted,
              ),
            ],
            const Divider(height: AppSpacing.xl),
            if (order.voucherCode?.isNotEmpty ?? false)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text('Voucher: ${order.voucherCode}'),
              ),
            if (order.discountAmount > 0) ...[
              _moneyRow('Subtotal', order.subtotal),
              _moneyRow('Delivery fee', order.deliveryFee),
              _moneyRow('Discount', -order.discountAmount),
              const Divider(height: AppSpacing.xl),
            ] else if (order.deliveryFee > 0) ...[
              _moneyRow('Subtotal', order.subtotal),
              _moneyRow('Delivery fee', order.deliveryFee),
              const Divider(height: AppSpacing.xl),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total', style: Theme.of(context).textTheme.titleMedium),
                Text(_money(order.total), style: AppText.price),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _money(double amount) => NumberFormat.currency(
        locale: 'en_PH',
        symbol: '₱',
        decimalDigits: amount % 1 == 0 ? 0 : 2,
      ).format(amount);

  Widget _moneyRow(String label, double amount) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text(_money(amount)),
          ],
        ),
      );
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.message,
    required this.action,
    this.actionLabel = 'Try again',
  });

  final IconData icon;
  final String message;
  final VoidCallback action;
  final String actionLabel;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 44, color: AppColors.gold),
              const SizedBox(height: AppSpacing.md),
              Text(message, textAlign: TextAlign.center, style: AppText.muted),
              const SizedBox(height: AppSpacing.md),
              FilledButton(onPressed: action, child: Text(actionLabel)),
            ],
          ),
        ),
      );
}

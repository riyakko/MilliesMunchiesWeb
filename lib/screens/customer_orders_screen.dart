import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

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
  List<BakeryOrder> _orders = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Online ordering is not configured on this device.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final orders = await service.fetchOrders(mineOnly: true);
      if (mounted) setState(() => _orders = orders);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            onPressed: _loading ? null : _loadOrders,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ContentContainer(
        maxWidth: 900,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _MessageState(
                    icon: Icons.cloud_off_outlined,
                    message: _error!,
                    action: _loadOrders,
                  )
                : _orders.isEmpty
                    ? _MessageState(
                        icon: Icons.bakery_dining_outlined,
                        message: 'No orders just yet. Your next favorite is waiting.',
                        action: () => context.go('/'),
                        actionLabel: 'Browse the menu',
                      )
                    : RefreshIndicator(
                        onRefresh: _loadOrders,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          itemCount: _orders.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: AppSpacing.md),
                          itemBuilder: (context, index) =>
                              _OrderCard(order: _orders[index]),
                        ),
                      ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final BakeryOrder order;

  @override
  Widget build(BuildContext context) {
    final date = DateFormat('MMM d, yyyy · h:mm a').format(order.createdAt.toLocal());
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
                'Pickup / delivery: ${order.deliveryDate}${order.deliveryTime == null ? '' : ' · ${order.deliveryTime}'}',
                style: AppText.muted,
              ),
            ],
            const Divider(height: AppSpacing.xl),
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

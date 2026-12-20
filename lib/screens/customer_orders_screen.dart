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
          loading: () => const _OrdersSkeletonList(),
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
            const SizedBox(height: AppSpacing.md),
            _OrderProgressTracker(
              status: order.status,
              isPickup: order.fulfillmentMethod == 'pickup',
            ),
            const Divider(height: AppSpacing.xl),
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(child: Text('${item.quantity} × ${item.name}')),
                    Text(
                      _money(item.total),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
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
                Text(
                  _money(order.total),
                  style: AppText.price.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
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
            Text(label, style: AppText.muted),
            Text(
              _money(amount),
              style: const TextStyle(
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
}

class _OrderProgressTracker extends StatelessWidget {
  const _OrderProgressTracker({
    required this.status,
    required this.isPickup,
  });

  final String status;
  final bool isPickup;

  int get _stepIndex {
    final lower = status.trim().toLowerCase();
    if (lower.contains('cancel')) return -1;
    if (lower.contains('deliver') ||
        lower.contains('complete') ||
        lower.contains('picked')) {
      return 3;
    }
    if (lower.contains('ready') || lower.contains('out for')) return 2;
    if (lower.contains('bak') ||
        lower.contains('prepar') ||
        lower.contains('confirm') ||
        lower.contains('process')) {
      return 1;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final current = _stepIndex;
    if (current < 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.08),
          borderRadius: AppRadius.inputAll,
        ),
        child: const Row(
          children: [
            Icon(Icons.cancel_outlined, size: 16, color: AppColors.danger),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'This order was cancelled.',
                style: TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ),
          ],
        ),
      );
    }

    final steps = [
      'Pending',
      'Baking',
      isPickup ? 'Ready' : 'On the way',
      isPickup ? 'Picked up' : 'Delivered',
    ];

    return Semantics(
      label: 'Order progress: ${steps[current]} (step ${current + 1} of 4)',
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            Expanded(
              child: Column(
                crossAxisAlignment: i == 0
                    ? CrossAxisAlignment.start
                    : i == steps.length - 1
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      if (i > 0)
                        Expanded(
                          child: Container(
                            height: 2.5,
                            color: i <= current
                                ? AppColors.accent
                                : AppColors.accent.withValues(alpha: 0.16),
                          ),
                        ),
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: i <= current
                              ? AppColors.accent
                              : AppColors.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: i <= current
                                ? AppColors.accent
                                : AppColors.accent.withValues(alpha: 0.28),
                            width: 1.5,
                          ),
                        ),
                        child: Icon(
                          i < current
                              ? Icons.check_rounded
                              : i == current
                                  ? Icons.circle
                                  : Icons.circle_outlined,
                          size: i < current ? 13 : 8,
                          color: i <= current
                              ? Colors.white
                              : AppColors.muted.withValues(alpha: 0.5),
                        ),
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            height: 2.5,
                            color: i < current
                                ? AppColors.accent
                                : AppColors.accent.withValues(alpha: 0.16),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    steps[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight:
                              i == current ? FontWeight.w700 : FontWeight.w500,
                          color: i <= current ? AppColors.text : AppColors.muted,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OrdersSkeletonList extends StatefulWidget {
  const _OrdersSkeletonList();

  @override
  State<_OrdersSkeletonList> createState() => _OrdersSkeletonListState();
}

class _OrdersSkeletonListState extends State<_OrdersSkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final alpha = 0.45 + _controller.value * 0.35;
        final bar = AppColors.accent.withValues(alpha: alpha * 0.22);
        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 24),
          itemCount: 3,
          separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (_, __) => Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _SkeletonPill(width: 110, height: 18, color: bar),
                      _SkeletonPill(width: 78, height: 24, color: bar),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _SkeletonPill(width: 160, height: 12, color: bar),
                  const SizedBox(height: 18),
                  _SkeletonPill(width: double.infinity, height: 14, color: bar),
                  const SizedBox(height: 14),
                  _SkeletonPill(width: 220, height: 14, color: bar),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SkeletonPill extends StatelessWidget {
  const _SkeletonPill({
    required this.width,
    required this.height,
    required this.color,
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }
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

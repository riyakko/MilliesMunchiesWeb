import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../utils/order_ticket.dart';
import '../widgets/artisan_backdrop.dart';
import '../widgets/cancel_order_dialog.dart';
import '../widgets/content_container.dart';
import '../widgets/delivery_map_tracker.dart';
import '../widgets/status_pill.dart';

class CustomerOrdersScreen extends ConsumerStatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  ConsumerState<CustomerOrdersScreen> createState() =>
      _CustomerOrdersScreenState();
}

enum _OrdersFilter { all, active, past }

class _CustomerOrdersScreenState extends ConsumerState<CustomerOrdersScreen> {
  _OrdersFilter _filter = _OrdersFilter.all;

  static bool _isPastOrder(BakeryOrder order) {
    final lower = order.status.trim().toLowerCase();
    return lower.contains('complete') ||
        lower.contains('deliver') ||
        lower.contains('picked') ||
        lower.contains('cancel');
  }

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
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('My Orders'),
        actions: [
          IconButton(
            tooltip: 'Refresh orders',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: () => _refreshOrders(userId),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ArtisanBackdrop(
        child: ContentContainer(
          maxWidth: 900,
        child: ordersAsync.when(
          loading: () => const _OrdersSkeletonList(),
          error: (error, _) => _MessageState(
            icon: Icons.cloud_off_outlined,
            message: friendlyServiceError(error),
            action: () => _refreshOrders(userId),
          ),
          data: (orders) {
            if (orders.isEmpty) {
              return _MessageState(
                icon: Icons.bakery_dining_outlined,
                message: 'No orders just yet. Your next favorite is waiting.',
                action: () => context.go('/'),
                actionLabel: 'Browse the menu',
              );
            }
            final activeOrders =
                orders.where((o) => !_isPastOrder(o)).toList();
            final pastOrders = orders.where(_isPastOrder).toList();
            final visible = switch (_filter) {
              _OrdersFilter.all => orders,
              _OrdersFilter.active => activeOrders,
              _OrdersFilter.past => pastOrders,
            };

            return RefreshIndicator(
              onRefresh: () => _refreshOrders(userId),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 20),
                children: [
                  // Filter pills: All / Active (Now) / Past (Before)
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      _OrderFilterPill(
                        label: 'All',
                        count: orders.length,
                        selected: _filter == _OrdersFilter.all,
                        onTap: () =>
                            setState(() => _filter = _OrdersFilter.all),
                      ),
                      _OrderFilterPill(
                        label: 'Active now',
                        count: activeOrders.length,
                        highlight: activeOrders.isNotEmpty,
                        selected: _filter == _OrdersFilter.active,
                        onTap: () =>
                            setState(() => _filter = _OrdersFilter.active),
                      ),
                      _OrderFilterPill(
                        label: 'Past orders',
                        count: pastOrders.length,
                        selected: _filter == _OrdersFilter.past,
                        onTap: () =>
                            setState(() => _filter = _OrdersFilter.past),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (visible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Text(
                          _filter == _OrdersFilter.active
                              ? 'No active orders right now.'
                              : 'No past orders yet.',
                          style: AppText.muted,
                        ),
                      ),
                    )
                  else if (_filter == _OrdersFilter.all) ...[
                    if (activeOrders.isNotEmpty) ...[
                      _OrdersSectionLabel(
                        title: 'In Progress',
                        count: activeOrders.length,
                        accent: true,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      for (var i = 0; i < activeOrders.length; i++) ...[
                        _OrderCard(
                          order: activeOrders[i],
                          defaultShowMap: i == 0,
                          onCancel: activeOrders[i].status == 'Pending'
                              ? () => _cancelOrder(activeOrders[i], userId)
                              : null,
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    ],
                    if (pastOrders.isNotEmpty) ...[
                      if (activeOrders.isNotEmpty)
                        const SizedBox(height: AppSpacing.sm),
                      _OrdersSectionLabel(
                        title: 'Past Orders',
                        count: pastOrders.length,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      for (final order in pastOrders) ...[
                        _OrderCard(order: order),
                        const SizedBox(height: AppSpacing.md),
                      ],
                    ],
                  ] else ...[
                    for (var i = 0; i < visible.length; i++) ...[
                      _OrderCard(
                        order: visible[i],
                        defaultShowMap: i == 0,
                        onCancel: visible[i].status == 'Pending'
                            ? () => _cancelOrder(visible[i], userId)
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ),
      ),
    );
  }

  Future<void> _cancelOrder(BakeryOrder order, String userId) async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    final reason = await showCancelOrderDialog(
      context,
      orderId: order.id,
      isAdmin: false,
    );
    if (reason == null || !mounted) return;
    try {
      await service.cancelOrderByCustomer(order.id, reason: reason);
      await _refreshOrders(userId);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Order #${order.id} has been cancelled.')),
          );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyServiceError(error))),
        );
      }
    }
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

class _OrderFilterPill extends StatelessWidget {
  const _OrderFilterPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$label ($count)',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.accent
                : AppColors.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.card : AppColors.text,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? AppColors.card.withValues(alpha: 0.22)
                      : highlight
                          ? const Color(0xFFB45309).withValues(alpha: 0.14)
                          : AppColors.line.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? AppColors.card
                        : highlight
                            ? const Color(0xFF9A5B13)
                            : AppColors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrdersSectionLabel extends StatelessWidget {
  const _OrdersSectionLabel({
    required this.title,
    required this.count,
    this.accent = false,
  });

  final String title;
  final int count;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (accent) ...[
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Color(0xFFB45309),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(width: 8),
        Text(
          '$count',
          style: AppText.muted.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _OrderCard extends StatefulWidget {
  const _OrderCard({
    required this.order,
    this.onCancel,
    this.defaultShowMap = false,
  });

  final BakeryOrder order;
  final VoidCallback? onCancel;
  final bool defaultShowMap;

  @override
  State<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<_OrderCard> {
  late bool _showMap;

  @override
  void initState() {
    super.initState();
    _showMap = widget.defaultShowMap;
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final onCancel = widget.onCancel;
    final date =
        DateFormat('MMM d, yyyy · h:mm a').format(order.createdAt.toLocal());
    final canShowMap = !_isOrderClosed(order.status);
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
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSpacing.sm,
                  children: [
                    Text(
                      formatOrderTicket(order.id),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                    Text(
                      'Order #${order.id}',
                      style: AppText.muted.copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
                StatusPill(order.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(date, style: AppText.muted),
            const SizedBox(height: AppSpacing.md),
            _OrderProgressTracker(
              status: order.status,
              isPickup: order.fulfillmentMethod == 'pickup',
              cancellationReason: order.cancellationReason,
              cancelledBy: order.cancelledBy,
            ),
            if (canShowMap) ...[
              const SizedBox(height: AppSpacing.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => setState(() => _showMap = !_showMap),
                  icon: Icon(
                    _showMap ? Icons.map_rounded : Icons.map_outlined,
                    size: 16,
                  ),
                  label: Text(
                    _showMap ? 'Hide live delivery map' : 'Show live delivery map',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ),
              if (_showMap) ...[
                const SizedBox(height: AppSpacing.xs),
                DeliveryMapTracker(
                  status: order.status,
                  isPickup: order.fulfillmentMethod == 'pickup',
                  deliveryZoneName: order.deliveryZoneName,
                  customerAddress: order.customerAddress,
                ),
              ],
            ],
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
            if (onCancel != null) ...[
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: BorderSide(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  onPressed: onCancel,
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text('Cancel order'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static bool _isOrderClosed(String status) {
    final lower = status.trim().toLowerCase();
    return lower.contains('cancel') ||
        lower.contains('complete') ||
        lower.contains('deliver') ||
        lower.contains('picked');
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
    this.cancellationReason,
    this.cancelledBy,
  });

  final String status;
  final bool isPickup;
  final String? cancellationReason;
  final String? cancelledBy;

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
        lower.contains('receiv') ||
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
      final hasReason = cancellationReason?.trim().isNotEmpty ?? false;
      final actor = cancelledBy == 'customer'
          ? 'Cancelled by you'
          : cancelledBy != null
              ? 'Cancelled by bakery'
              : 'Order cancelled';
      final message = hasReason
          ? '$actor · ${cancellationReason!.trim()}'
          : 'This order was cancelled.';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.08),
          borderRadius: AppRadius.inputAll,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.cancel_outlined,
              size: 16,
              color: AppColors.danger,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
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

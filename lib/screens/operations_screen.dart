import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../services/bakery_service.dart';
import 'admin_delivery_panel.dart';
import 'admin_inventory_panel.dart';
import 'admin_dashboard_panel.dart';
import 'admin_voucher_panel.dart';
import '../theme/theme.dart';
import '../utils/order_ticket.dart';
import '../models/ingredient.dart';
import '../models/product_recipe.dart';
import '../services/inventory_service.dart';
import '../widgets/artisan_backdrop.dart';
import '../widgets/cancel_order_dialog.dart';
import '../widgets/millie_cat.dart';
import '../widgets/status_pill.dart';

enum OperationsTab {
  dashboard,
  orders,
  menu,
  inventory,
  vouchers,
  delivery,
  stock,
}

class OperationsScreen extends ConsumerStatefulWidget {
  const OperationsScreen({super.key, required this.initialTab});

  final OperationsTab initialTab;

  @override
  ConsumerState<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends ConsumerState<OperationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final bool _isAdmin;
  late final List<OperationsTab> _availableTabs;
  final ValueNotifier<MillieCatEvent?> _millieEvents = ValueNotifier(null);
  bool _showMillie = true;
  DateTime _lastMillieQuipAt = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<List<BakeryOrder>>? _pendingBadgeSub;
  int _pendingCount = 0;

  @override
  void initState() {
    super.initState();
    _isAdmin = ref.read(authControllerProvider).role == UserRole.admin;
    _availableTabs = _isAdmin
        ? [
            OperationsTab.dashboard,
            OperationsTab.orders,
            OperationsTab.menu,
            OperationsTab.inventory,
            OperationsTab.vouchers,
            OperationsTab.delivery,
          ]
        : [OperationsTab.orders, OperationsTab.stock];
    final requestedIndex = _availableTabs.indexOf(widget.initialTab);
    _tabs = TabController(
      length: _availableTabs.length,
      initialIndex: requestedIndex < 0 ? 0 : requestedIndex,
      vsync: this,
    );
    _tabs.addListener(_onTabChanged);
    final service = ref.read(bakeryServiceProvider);
    if (service != null) {
      _pendingBadgeSub = service.watchOrders().listen(
        (orders) {
          final count =
              orders.where((o) => o.status == 'Pending').length;
          if (mounted && count != _pendingCount) {
            setState(() => _pendingCount = count);
          }
        },
        onError: (_) {},
      );
    }
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
    if (_tabs.indexIsChanging || !_showMillie) return;
    final now = DateTime.now();
    if (now.difference(_lastMillieQuipAt).inSeconds < 5) return;
    _lastMillieQuipAt = now;
    final tab = _availableTabs[_tabs.index];
    final line = switch (tab) {
      OperationsTab.dashboard => 'Checking the numbers? Good. Keep it moving.',
      OperationsTab.orders => 'Pending orders won’t bake themselves.',
      OperationsTab.menu => 'Touch the menu carefully. I approved those recipes.',
      OperationsTab.inventory => 'Count the flour twice. Don’t run out.',
      OperationsTab.vouchers => 'Don’t give away too many discounts.',
      OperationsTab.delivery => 'Make sure the cookies arrive warm.',
      OperationsTab.stock => 'Low stock is unacceptable. Restock it.',
    };
    _millieEvents.value = MillieCatEvent(line: line);
  }

  (IconData, String) _tabMeta(OperationsTab tab) => switch (tab) {
        OperationsTab.dashboard => (Icons.insights_outlined, 'Overview'),
        OperationsTab.orders => (Icons.receipt_long_outlined, 'Orders'),
        OperationsTab.menu => (Icons.cake_outlined, 'Catalog'),
        OperationsTab.inventory => (Icons.inventory_2_outlined, 'Inventory'),
        OperationsTab.vouchers => (Icons.local_offer_outlined, 'Vouchers'),
        OperationsTab.delivery => (Icons.delivery_dining_outlined, 'Delivery'),
        OperationsTab.stock => (Icons.inventory_2_outlined, 'Stock'),
      };

  @override
  void dispose() {
    unawaited(_pendingBadgeSub?.cancel());
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    _millieEvents.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final isMobileNav = MediaQuery.sizeOf(context).width < 768;
    final roleLabel = _isAdmin ? 'Admin' : 'Staff';
    final userName = auth.profile?.username.trim();
    final activeTab = _availableTabs[_tabs.index];
    final (activeIcon, activeLabel) = _tabMeta(activeTab);
    final tabNames = _availableTabs.map((tab) {
      final (icon, label) = _tabMeta(tab);
      final showBadge = tab == OperationsTab.orders && _pendingCount > 0;
      return Tab(
        height: 36,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Text(label),
            if (showBadge) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFB45309),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$_pendingCount',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.card,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }).toList();
    final horizontalPad = isMobileNav ? AppSpacing.sm : AppSpacing.lg;
    final roleChipText = userName != null &&
            userName.isNotEmpty &&
            userName.toLowerCase() != roleLabel.toLowerCase()
        ? '$roleLabel · $userName'
        : roleLabel;

    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: isMobileNav
          ? Drawer(
              backgroundColor: AppColors.card,
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 16, 16),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset(
                              'assets/images/favicon.png',
                              width: 38,
                              height: 38,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Bakery Operations',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  roleChipText,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(color: AppColors.line, height: 1),
                    const SizedBox(height: AppSpacing.sm),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        children: [
                          for (var i = 0; i < _availableTabs.length; i++)
                            Builder(
                              builder: (ctx) {
                                final (icon, label) =
                                    _tabMeta(_availableTabs[i]);
                                final selected = _tabs.index == i;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Semantics(
                                    button: true,
                                    selected: selected,
                                    label: label,
                                    child: ListTile(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      selected: selected,
                                      selectedTileColor: AppColors.accent
                                          .withValues(alpha: 0.12),
                                      leading: Icon(
                                        icon,
                                        size: 20,
                                        color: selected
                                            ? AppColors.accent
                                            : AppColors.muted,
                                      ),
                                      title: Text(
                                        label,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: selected
                                              ? AppColors.text
                                              : AppColors.muted,
                                        ),
                                      ),
                                      trailing: _availableTabs[i] ==
                                                  OperationsTab.orders &&
                                              _pendingCount > 0
                                          ? Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFB45309),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                '$_pendingCount',
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.card,
                                                  fontFeatures: [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                ),
                                              ),
                                            )
                                          : null,
                                      onTap: () {
                                        _tabs.animateTo(i);
                                        Navigator.of(ctx).pop();
                                      },
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                    const Divider(color: AppColors.line, height: 1),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Column(
                        children: [
                          ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            leading: const Icon(
                              Icons.storefront_outlined,
                              size: 20,
                              color: AppColors.text,
                            ),
                            title: const Text(
                              'View Storefront',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            onTap: () {
                              Navigator.of(context).pop();
                              context.go('/');
                            },
                          ),
                          ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            leading: const Icon(
                              Icons.logout_rounded,
                              size: 20,
                              color: AppColors.danger,
                            ),
                            title: const Text(
                              'Sign Out',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.danger,
                              ),
                            ),
                            onTap: () async {
                              Navigator.of(context).pop();
                              await ref
                                  .read(authControllerProvider.notifier)
                                  .signOut();
                              if (context.mounted) context.go('/');
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(isMobileNav ? 60 : 112),
        child: Material(
          color: AppColors.card,
          child: SafeArea(
            bottom: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top bar row
                Container(
                  height: 60,
                  decoration: isMobileNav
                      ? const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: AppColors.line),
                          ),
                        )
                      : null,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1120),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontalPad),
                        child: Row(
                          children: [
                            if (isMobileNav) ...[
                              Builder(
                                builder: (ctx) => IconButton(
                                  tooltip: 'Open navigation menu',
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  onPressed: () =>
                                      Scaffold.of(ctx).openDrawer(),
                                  icon: const Icon(Icons.menu_rounded),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                activeIcon,
                                size: 20,
                                color: AppColors.accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  activeLabel,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontSize: 19),
                                ),
                              ),
                            ] else ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.asset(
                                  'assets/images/favicon.png',
                                  width: 36,
                                  height: 36,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Bakery Operations',
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(fontSize: 22),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.accent
                                            .withValues(alpha: 0.1),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: AppColors.accent
                                              .withValues(alpha: 0.25),
                                        ),
                                      ),
                                      child: Text(
                                        roleChipText,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            IconButton(
                              tooltip: _showMillie
                                  ? 'Hide Millie'
                                  : 'Summon Millie',
                              constraints: const BoxConstraints(
                                minWidth: 44,
                                minHeight: 44,
                              ),
                              onPressed: () =>
                                  setState(() => _showMillie = !_showMillie),
                              icon: Icon(
                                _showMillie ? Icons.pets : Icons.pets_outlined,
                                size: 20,
                                color: _showMillie
                                    ? AppColors.accent
                                    : AppColors.muted,
                              ),
                            ),
                            if (!isMobileNav) ...[
                              OutlinedButton.icon(
                                onPressed: () => context.go('/'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.text,
                                  side: const BorderSide(color: AppColors.line),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                icon: const Icon(
                                  Icons.storefront_outlined,
                                  size: 18,
                                ),
                                label: const Text('Storefront'),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              IconButton(
                                tooltip: 'Sign out',
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: () async {
                                  await ref
                                      .read(authControllerProvider.notifier)
                                      .signOut();
                                  if (context.mounted) context.go('/');
                                },
                                icon: const Icon(Icons.logout_rounded, size: 20),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Desktop TabBar row — sleek inline pill tabs aligned to the 1120px grid
                if (!isMobileNav)
                  Container(
                    height: 52,
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppColors.line),
                        bottom: BorderSide(color: AppColors.line),
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: 7,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TabBar(
                              controller: _tabs,
                              isScrollable: true,
                              tabAlignment: TabAlignment.start,
                              indicator: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color:
                                      AppColors.accent.withValues(alpha: 0.25),
                                ),
                              ),
                              indicatorSize: TabBarIndicatorSize.tab,
                              splashBorderRadius: BorderRadius.circular(999),
                              labelPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              labelColor: AppColors.text,
                              unselectedLabelColor: AppColors.muted,
                              dividerColor: Colors.transparent,
                              labelStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              unselectedLabelStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                              tabs: tabNames,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: ArtisanBackdrop(
        child: Stack(
          children: [
            TabBarView(
            controller: _tabs,
            children: [
              for (final tab in _availableTabs)
                switch (tab) {
                  OperationsTab.dashboard => const AdminDashboardPanel(),
                  OperationsTab.orders => _OrdersPanel(
                      activeOnly: !_isAdmin,
                      onStatusUpdated: (orderId, status) {
                        if (!_showMillie) return;
                        _millieEvents.value = MillieCatEvent(
                          line: 'Order #$orderId → $status. Keep the ovens moving.',
                          celebrate: status == 'Completed',
                        );
                      },
                    ),
                  OperationsTab.menu => const _MenuPanel(),
                  OperationsTab.inventory => const AdminInventoryPanel(),
                  OperationsTab.vouchers => const AdminVoucherPanel(),
                  OperationsTab.delivery => const AdminDeliveryPanel(),
                  OperationsTab.stock => const _StockPanel(),
                },
            ],
          ),
          if (_showMillie)
            Positioned.fill(
              child: MillieCatOverlay(
                eventNotifier: _millieEvents,
                adminMode: true,
                floorBottom: 10,
              ),
            ),
        ],
      ),
      ),
    );
  }
}

const _orderStatuses = [
  'Pending',
  'Received',
  'Preparing',
  'Ready',
  'Out for delivery',
  'Completed',
  'Cancelled',
];
const _staffOrderStatuses = [
  'Pending',
  'Received',
  'Preparing',
  'Ready',
  'Out for delivery',
  'Completed',
];

class _OrdersPanel extends ConsumerStatefulWidget {
  const _OrdersPanel({
    required this.activeOnly,
    this.onStatusUpdated,
  });

  final bool activeOnly;
  final void Function(int orderId, String status)? onStatusUpdated;

  @override
  ConsumerState<_OrdersPanel> createState() => _OrdersPanelState();
}

class _OrdersPanelState extends ConsumerState<_OrdersPanel> {
  final _searchController = TextEditingController();
  List<BakeryOrder> _orders = const [];
  StreamSubscription<List<BakeryOrder>>? _ordersSubscription;
  String _statusFilter = 'All statuses';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  @override
  void dispose() {
    unawaited(_ordersSubscription?.cancel());
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Connect Supabase to manage bakery orders.';
      });
      return;
    }
    await _ordersSubscription?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    _ordersSubscription = service.watchOrders().listen(
      (orders) {
        if (!mounted) return;
        final visibleOrders = widget.activeOnly
            ? orders
                .where((order) =>
                    !{'Completed', 'Cancelled'}.contains(order.status))
                .toList()
            : orders;
        setState(() {
          _orders = visibleOrders;
          _loading = false;
          _error = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = friendlyServiceError(error);
        });
      },
    );
  }

  Future<void> _setStatus(BakeryOrder order, String status) async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    String? reason;
    if (status == 'Cancelled') {
      reason = await showCancelOrderDialog(
        context,
        orderId: order.id,
        isAdmin: true,
      );
      if (reason == null || !mounted) return;
    }
    try {
      await service.updateOrderStatus(
        order.id,
        status,
        cancellationReason: reason,
        cancelledBy: 'admin',
      );
      widget.onStatusUpdated?.call(order.id, status);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
              SnackBar(content: Text('Order #${order.id}: $status')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyServiceError(error))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final filtered = _orders.where((order) {
      final matchesStatus =
          _statusFilter == 'All statuses' || order.status == _statusFilter;
      final matchesCustomer = query.isEmpty ||
          order.customerName.toLowerCase().contains(query) ||
          order.id.toString().contains(query) ||
          formatOrderTicket(order.id).toLowerCase().contains(query) ||
          (order.customerPhone?.toLowerCase().contains(query) ?? false) ||
          (order.customerEmail?.toLowerCase().contains(query) ?? false);
      return matchesStatus && matchesCustomer;
    }).toList();

    final isCompact = MediaQuery.sizeOf(context).width < 600;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: EdgeInsets.all(isCompact ? AppSpacing.md : AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: isCompact ? double.infinity : 300,
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Search ticket, customer, or order #',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
              ),
              SizedBox(
                width: isCompact ? 200 : 210,
                child: DropdownButtonFormField<String>(
                  initialValue: _statusFilter,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [
                    'All statuses',
                    ...(widget.activeOnly
                        ? _staffOrderStatuses
                        : _orderStatuses),
                  ]
                      .map((status) => DropdownMenuItem(
                            value: status,
                            child: Text(status),
                          ))
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _statusFilter = value ?? 'All statuses'),
                ),
              ),
              IconButton(
                tooltip: 'Refresh orders',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: _loading ? null : _loadOrders,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Expanded(
            child: _loading
                ? ListView.separated(
                    itemCount: 4,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (_, __) => Container(
                      height: 112,
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: AppColors.line),
                      ),
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 140,
                            height: 16,
                            decoration: BoxDecoration(
                              color: AppColors.line.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          Container(
                            width: 220,
                            height: 12,
                            decoration: BoxDecoration(
                              color: AppColors.line.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          Container(
                            width: 100,
                            height: 12,
                            decoration: BoxDecoration(
                              color: AppColors.line.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : _error != null
                    ? _PanelMessage(message: _error!, onRetry: _loadOrders)
                    : filtered.isEmpty
                        ? const _PanelMessage(
                            message: 'No orders match your search.',
                          )
                        : RefreshIndicator(
                            onRefresh: _loadOrders,
                            child: ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.md),
                              itemBuilder: (context, index) => _OrderAdminCard(
                                order: filtered[index],
                                availableStatuses: widget.activeOnly
                                    ? _staffOrderStatuses
                                    : _orderStatuses,
                                onStatusChanged: (status) =>
                                    _setStatus(filtered[index], status),
                                onInspect: () =>
                                    _showOrderDetails(filtered[index]),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    ),
      ),
    );
  }

  void _showOrderDetails(BakeryOrder order) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Order #${order.id}'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Customer: ${order.customerName}'),
                if (order.isGuest)
                  const Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('Guest checkout'),
                  ),
                if (order.customerPhone?.isNotEmpty ?? false)
                  Text('Phone: ${order.customerPhone}'),
                if (order.customerEmail?.isNotEmpty ?? false)
                  Text('Email: ${order.customerEmail}'),
                if (order.customerAddress?.isNotEmpty ?? false)
                  Text('Address: ${order.customerAddress}'),
                if (order.deliveryNotes?.isNotEmpty ?? false)
                  Text('Notes: ${order.deliveryNotes}'),
                if (order.cancellationReason?.isNotEmpty ?? false) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Cancelled (${order.cancelledBy == 'customer' ? 'by customer' : 'by bakery'}): ${order.cancellationReason}',
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                Text(
                  'Placed: ${DateFormat('MMM d, yyyy · h:mm a').format(order.createdAt.toLocal())}',
                ),
                if (order.deliveryDate != null)
                  Text(
                    '${order.fulfillmentMethod == 'pickup' ? 'Pickup' : 'Delivery'}${order.deliveryZoneName == null ? '' : ' · ${order.deliveryZoneName}'}: ${order.deliveryDate}${order.deliveryTime == null ? '' : ' · ${order.deliveryTime}'}',
                  ),
                Text('Payment: ${_paymentLabel(order.paymentMethod)}'),
                const Divider(height: AppSpacing.xl),
                for (final item in order.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: Row(
                      children: [
                        Expanded(
                            child: Text('${item.quantity} × ${item.name}')),
                        Text(_money(item.total)),
                      ],
                    ),
                  ),
                const Divider(height: AppSpacing.xl),
                Text('Subtotal: ${_money(order.subtotal)}'),
                if (order.deliveryFee > 0)
                  Text('Delivery fee: ${_money(order.deliveryFee)}'),
                if (order.voucherCode?.isNotEmpty ?? false)
                  Text('Voucher: ${order.voucherCode}'),
                if (order.discountAmount > 0)
                  Text('Discount: -${_money(order.discountAmount)}'),
                Text('Total: ${_money(order.total)}',
                    style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _OrderAdminCard extends StatelessWidget {
  const _OrderAdminCard({
    required this.order,
    required this.availableStatuses,
    required this.onStatusChanged,
    required this.onInspect,
  });

  final BakeryOrder order;
  final List<String> availableStatuses;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback onInspect;

  (String nextStatus, String ctaLabel, IconData ctaIcon)? _nextAction() {
    final isPickup = order.fulfillmentMethod == 'pickup';
    final candidate = switch (order.status) {
      'Pending' => ('Received', 'Confirm order', Icons.check_circle_outline),
      'Received' => ('Preparing', 'Start baking', Icons.local_fire_department_outlined),
      'Preparing' => ('Ready', 'Mark ready', Icons.inventory_outlined),
      'Ready' => isPickup
          ? ('Completed', 'Mark picked up', Icons.task_alt_rounded)
          : ('Out for delivery', 'Send out', Icons.delivery_dining_outlined),
      'Out for delivery' => ('Completed', 'Mark delivered', Icons.task_alt_rounded),
      _ => null,
    };
    if (candidate == null || !availableStatuses.contains(candidate.$1)) {
      return null;
    }
    return candidate;
  }

  @override
  Widget build(BuildContext context) {
    final next = _nextAction();
    final isPending = order.status == 'Pending';
    final visibleItems = order.items.take(4).toList();
    final extraCount = order.items.length - visibleItems.length;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(
          color: isPending
              ? AppColors.gold.withValues(alpha: 0.65)
              : AppColors.line,
          width: isPending ? 1.2 : 1,
        ),
      ),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      children: [
                        Text(
                          formatOrderTicket(order.id),
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ],
                                  ),
                        ),
                        Text(
                          '#${order.id}',
                          style: AppText.muted.copyWith(fontSize: 12.5),
                        ),
                        if (order.isGuest)
                          const Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text('Guest'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${order.customerName} · ${order.fulfillmentMethod == 'pickup' ? 'Pickup' : 'Delivery'} · ${DateFormat('MMM d, yyyy · h:mm a').format(order.createdAt.toLocal())}',
                      style: AppText.muted.copyWith(fontSize: 12.5),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusPill(order.status),
                    const SizedBox(width: AppSpacing.md),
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
            const SizedBox(height: AppSpacing.md),
            // Item pills — scannable at a glance
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in visibleItems)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(
                      '${item.quantity}× ${item.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                if (extraCount > 0)
                  InkWell(
                    onTap: onInspect,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '+$extraCount more',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (order.status == 'Cancelled' &&
                (order.cancellationReason?.isNotEmpty ?? false)) ...[
              const SizedBox(height: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 16,
                      color: AppColors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cancelled by ${order.cancelledBy == 'customer' ? 'customer' : 'bakery'}: ${order.cancellationReason}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (next != null)
                  FilledButton.icon(
                    onPressed: () => onStatusChanged(next.$1),
                    icon: Icon(next.$3, size: 18),
                    label: Text(next.$2),
                  ),
                OutlinedButton.icon(
                  onPressed: onInspect,
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('Details'),
                ),
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('order-status-${order.id}-${order.status}'),
                    initialValue: order.status,
                    decoration: const InputDecoration(
                      labelText: 'Change status',
                      isDense: true,
                    ),
                      items: availableStatuses
                          .map((status) => DropdownMenuItem(
                                value: status,
                                child: Text(status),
                              ))
                          .toList(),
                      onChanged: (value) {
                        if (value != null && value != order.status) {
                          onStatusChanged(value);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
  }
}

class _StockPanel extends ConsumerStatefulWidget {
  const _StockPanel();

  @override
  ConsumerState<_StockPanel> createState() => _StockPanelState();
}

class _StockPanelState extends ConsumerState<_StockPanel> {
  List<MenuProduct> _products = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStock();
  }

  Future<void> _loadStock() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Connect Supabase to update stock.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await service.fetchManageMenu();
      if (mounted) setState(() => _products = products);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editQuantity(MenuProduct product) async {
    final quantity = await showDialog<int>(
      context: context,
      builder: (context) =>
          _StockQuantityEditor(initialQuantity: product.stockQuantity),
    );
    if (quantity == null) return;
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    try {
      await service.updateStock(
        id: product.id,
        quantity: quantity,
        availability: product.availability,
      );
      await _loadStock();
      if (mounted) _showMessage('Stock count updated.');
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  Future<void> _setAvailability(MenuProduct product, bool available) async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    try {
      await service.updateAvailability(product.id, available);
      await _loadStock();
      if (mounted) {
        _showMessage(
          available
              ? 'Item is available to order.'
              : 'Item marked unavailable.',
        );
      }
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Stock updates · ${_products.length} products',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh stock',
                  onPressed: _loading ? null : _loadStock,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            Text(
              'Staff can only change stock counts and availability. Product details and catalog actions are admin-only.',
              style: AppText.muted,
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? _PanelMessage(message: _error!, onRetry: _loadStock)
                      : _products.isEmpty
                          ? const _PanelMessage(
                              message: 'No products are in the catalog.',
                            )
                          : ListView.separated(
                              itemCount: _products.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (context, index) {
                                final product = _products[index];
                                return Card(
                                  child: ListTile(
                                    title: Text(product.name),
                                    subtitle: Text(
                                      '${product.stockQuantity == null ? 'Untracked' : '${product.stockQuantity} units'}${product.stockQuantity != null && product.stockQuantity! < 5 ? ' · Low stock' : ''} · ${product.category}',
                                    ),
                                    trailing: Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: AppSpacing.sm,
                                      children: [
                                        Switch(
                                          value: product.availability,
                                          onChanged: (value) =>
                                              _setAvailability(product, value),
                                        ),
                                        IconButton(
                                          tooltip: 'Update stock count',
                                          onPressed: () =>
                                              _editQuantity(product),
                                          icon: const Icon(
                                              Icons.edit_note_outlined),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      );
}

class _StockQuantityEditor extends StatefulWidget {
  const _StockQuantityEditor({required this.initialQuantity});

  final int? initialQuantity;

  @override
  State<_StockQuantityEditor> createState() => _StockQuantityEditorState();
}

class _StockQuantityEditorState extends State<_StockQuantityEditor> {
  late final TextEditingController _quantityController;

  @override
  void initState() {
    super.initState();
    _quantityController = TextEditingController(
      text: widget.initialQuantity?.toString() ?? '0',
    );
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Update stock'),
        content: TextFormField(
          controller: _quantityController,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Units on hand'),
          validator: (value) {
            final quantity = int.tryParse(value ?? '');
            return quantity == null || quantity < 0
                ? 'Enter a whole number greater than or equal to zero.'
                : null;
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final quantity = int.tryParse(_quantityController.text.trim());
              if (quantity == null || quantity < 0) return;
              Navigator.pop(context, quantity);
            },
            child: const Text('Save stock'),
          ),
        ],
      );
}

class _MenuPanel extends ConsumerStatefulWidget {
  const _MenuPanel();

  @override
  ConsumerState<_MenuPanel> createState() => _MenuPanelState();
}

class _MenuPanelState extends ConsumerState<_MenuPanel> {
  List<MenuProduct> _products = const [];
  List<Map<String, dynamic>> _categories = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMenu();
  }

  Future<void> _loadMenu() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Connect Supabase to manage the menu.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        service.fetchManageMenu(),
        service.fetchCategories(),
      ]);
      if (mounted) {
        setState(() {
          _products = results[0] as List<MenuProduct>;
          _categories = results[1] as List<Map<String, dynamic>>;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 600;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Padding(
          padding: EdgeInsets.all(isCompact ? AppSpacing.md : AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isCompact) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_products.length} menu items',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh menu',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: _loading ? null : _loadMenu,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: ref.read(inventoryServiceProvider) == null
                            ? null
                            : _editCookieFlavorRecipes,
                        icon: const Icon(Icons.cookie_outlined, size: 18),
                        label: const Text('Cookie recipes'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed:
                            _categories.isEmpty ? null : () => _editProduct(),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add item'),
                      ),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_products.length} menu items',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh menu',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: _loading ? null : _loadMenu,
                      icon: const Icon(Icons.refresh),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    OutlinedButton.icon(
                      onPressed: ref.read(inventoryServiceProvider) == null
                          ? null
                          : _editCookieFlavorRecipes,
                      icon: const Icon(Icons.cookie_outlined, size: 18),
                      label: const Text('Cookie recipes'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.icon(
                      onPressed:
                          _categories.isEmpty ? null : () => _editProduct(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add item'),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: ClipRect(
                  child: _loading
                    ? ListView.separated(
                        itemCount: 6,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, __) => Container(
                          height: 82,
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(color: AppColors.line),
                          ),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 180,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: AppColors.line.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                width: 120,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: AppColors.line.withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _error != null
                        ? _PanelMessage(message: _error!, onRetry: _loadMenu)
                        : _products.isEmpty
                            ? const _PanelMessage(
                                message: 'Your menu is empty.')
                            : LayoutBuilder(
                                builder: (context, constraints) {
                                  final twoCol = constraints.maxWidth >= 780;
                                  if (!twoCol) {
                                    return ListView.separated(
                                      itemCount: _products.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: AppSpacing.sm),
                                      itemBuilder: (context, index) =>
                                          _MenuProductCard(
                                        product: _products[index],
                                        onEdit: () =>
                                            _editProduct(_products[index]),
                                        onDelete: () =>
                                            _confirmDelete(_products[index]),
                                        onAvailabilityChanged: (available) =>
                                            _toggleAvailability(
                                                _products[index], available),
                                      ),
                                    );
                                  }
                                  return GridView.builder(
                                    itemCount: _products.length,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      mainAxisExtent: 104,
                                      crossAxisSpacing: AppSpacing.md,
                                      mainAxisSpacing: AppSpacing.sm,
                                    ),
                                    itemBuilder: (context, index) =>
                                        _MenuProductCard(
                                      product: _products[index],
                                      onEdit: () =>
                                          _editProduct(_products[index]),
                                      onDelete: () =>
                                          _confirmDelete(_products[index]),
                                      onAvailabilityChanged: (available) =>
                                          _toggleAvailability(
                                              _products[index], available),
                                    ),
                                  );
                                },
                              ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editProduct([MenuProduct? product]) async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ProductEditor(
        service: service,
        inventoryService: ref.read(inventoryServiceProvider),
        categories: _categories,
        product: product,
      ),
    );
    if (saved == true) {
      await _loadMenu();
      if (mounted) _showMessage('Menu item saved.');
    }
  }

  Future<void> _editCookieFlavorRecipes() async {
    final service = ref.read(bakeryServiceProvider);
    final inventoryService = ref.read(inventoryServiceProvider);
    if (service == null || inventoryService == null) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _CookieFlavorRecipeEditor(
        service: service,
        inventoryService: inventoryService,
      ),
    );
  }

  Future<void> _toggleAvailability(
    MenuProduct product,
    bool availability,
  ) async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    try {
      await service.saveProduct(
        id: product.id,
        name: product.name,
        description: product.description,
        price: product.price,
        category: product.category,
        imagePath: product.imagePath,
        availability: availability,
        ingredients: product.ingredients,
        stockQuantity: product.stockQuantity,
      );
      await _loadMenu();
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  Future<void> _confirmDelete(MenuProduct product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete menu item?'),
        content: Text('“${product.name}” will be removed from the menu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep item'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    try {
      await service.deleteProduct(product.id);
      await _loadMenu();
      if (mounted) _showMessage('Menu item deleted.');
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _MenuProductCard extends StatelessWidget {
  const _MenuProductCard({
    required this.product,
    required this.onEdit,
    required this.onDelete,
    required this.onAvailabilityChanged,
  });

  final MenuProduct product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onAvailabilityChanged;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.sm,
          ),
          title: Text(product.name),
          subtitle: Text(
            '${product.category} · ${_money(product.price)} · ${product.stockQuantity == null ? 'Untracked' : '${product.stockQuantity} in stock'}${product.availability ? '' : ' · Unavailable'}',
          ),
          trailing: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.xs,
            children: [
              Switch(
                value: product.availability,
                onChanged: onAvailabilityChanged,
              ),
              IconButton(
                tooltip: 'Edit ${product.name}',
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete ${product.name}',
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      );
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor({
    required this.service,
    required this.inventoryService,
    required this.categories,
    this.product,
  });

  final BakeryService service;
  final InventoryService? inventoryService;
  final List<Map<String, dynamic>> categories;
  final MenuProduct? product;

  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _price;
  late final TextEditingController _ingredients;
  late final TextEditingController _stockQuantity;
  late final TextEditingController _imagePath;
  late String _category;
  late bool _available;
  final List<_RecipeDraft> _recipes = [];
  List<Ingredient> _availableIngredients = const [];
  bool _loadingIngredients = true;
  String? _ingredientError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: product?.name ?? '');
    _description = TextEditingController(text: product?.description ?? '');
    _price = TextEditingController(text: product?.price.toString() ?? '');
    _ingredients = TextEditingController(
      text: product?.ingredients.join(', ') ?? '',
    );
    _stockQuantity =
        TextEditingController(text: product?.stockQuantity?.toString() ?? '');
    _imagePath = TextEditingController(text: product?.imagePath ?? '');
    _category = product?.category ?? widget.categories.first['name'] as String;
    _available = product?.availability ?? true;
    for (final recipe in product?.recipes ?? const []) {
      _recipes.add(_RecipeDraft(
        ingredientId: recipe.ingredientId,
        quantity: recipe.quantityPerProduct,
      ));
    }
    _loadIngredients();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _price.dispose();
    _ingredients.dispose();
    _stockQuantity.dispose();
    _imagePath.dispose();
    for (final recipe in _recipes) {
      recipe.dispose();
    }
    super.dispose();
  }

  Future<void> _loadIngredients() async {
    final service = widget.inventoryService;
    if (service == null) {
      setState(() {
        _loadingIngredients = false;
        _ingredientError = 'Connect inventory to add recipe quantities.';
      });
      return;
    }
    try {
      final ingredients = await service.fetchIngredients();
      if (mounted) {
        setState(() {
          _availableIngredients = ingredients;
          _loadingIngredients = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _ingredientError = friendlyServiceError(error);
          _loadingIngredients = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_recipes.any((recipe) => recipe.ingredientId == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Choose an ingredient for each recipe row.')),
      );
      return;
    }
    if (_recipes.map((recipe) => recipe.ingredientId).toSet().length !=
        _recipes.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose each ingredient only once per recipe.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final recipeIngredients = _recipes
          .map((recipe) => _ingredientFor(recipe.ingredientId))
          .whereType<Ingredient>()
          .map((ingredient) => ingredient.name)
          .toList();
      final productId = await widget.service.saveProduct(
        id: widget.product?.id,
        name: _name.text,
        description: _description.text,
        price: double.parse(_price.text),
        category: _category,
        imagePath: _imagePath.text,
        availability: _available,
        ingredients: recipeIngredients.isEmpty
            ? _ingredients.text
                .split(',')
                .map((ingredient) => ingredient.trim())
                .where((ingredient) => ingredient.isNotEmpty)
                .toList()
            : recipeIngredients,
        stockQuantity: int.tryParse(_stockQuantity.text.trim()),
      );
      await widget.service.saveProductRecipes(
        productId,
        _recipes
            .map((recipe) => (
                  ingredientId: recipe.ingredientId!,
                  quantityPerProduct: double.parse(recipe.quantity.text),
                ))
            .toList(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyServiceError(error))),
        );
        setState(() => _saving = false);
      }
    }
  }

  Ingredient? _ingredientFor(int? id) {
    for (final ingredient in _availableIngredients) {
      if (ingredient.id == id) return ingredient;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title:
            Text(widget.product == null ? 'Add menu item' : 'Edit menu item'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? 'Enter a name.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _description,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _ingredients,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Ingredients (comma-separated)',
                      hintText: 'Flour, butter, sugar',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Recipe stock usage per item',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      TextButton.icon(
                        onPressed:
                            _loadingIngredients || _availableIngredients.isEmpty
                                ? null
                                : () => setState(() {
                                      _recipes.add(_RecipeDraft());
                                    }),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  if (_loadingIngredients)
                    const LinearProgressIndicator()
                  else if (_ingredientError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _ingredientError!,
                        style: AppText.muted,
                      ),
                    )
                  else if (_availableIngredients.isEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Add ingredients in Inventory before setting recipes.',
                        style: AppText.muted,
                      ),
                    )
                  else if (_recipes.isEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'No recipe quantities linked. This item will not consume ingredient stock.',
                        style: AppText.muted,
                      ),
                    )
                  else
                    for (final recipe in _recipes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: DropdownButtonFormField<int>(
                                initialValue: _availableIngredients.any(
                                        (ingredient) =>
                                            ingredient.id ==
                                            recipe.ingredientId)
                                    ? recipe.ingredientId
                                    : null,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Ingredient',
                                ),
                                items: _availableIngredients
                                    .map((ingredient) => DropdownMenuItem<int>(
                                          value: ingredient.id,
                                          child: Text(
                                            '${ingredient.name} (${ingredient.unit})',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (value) =>
                                    setState(() => recipe.ingredientId = value),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              flex: 2,
                              child: TextFormField(
                                controller: recipe.quantity,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: InputDecoration(
                                  labelText: 'Qty / item',
                                  suffixText:
                                      _ingredientFor(recipe.ingredientId)?.unit,
                                ),
                                validator: (value) {
                                  final amount = double.tryParse(value ?? '');
                                  return amount == null || amount <= 0
                                      ? 'Enter a positive amount.'
                                      : null;
                                },
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove recipe row',
                              onPressed: () => setState(() {
                                _recipes.remove(recipe);
                                recipe.dispose();
                              }),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _price,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Price (₱)',
                      prefixText: '₱ ',
                    ),
                    validator: (value) {
                      final price = double.tryParse(value ?? '');
                      return price == null || price <= 0
                          ? 'Enter a price greater than zero.'
                          : null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _stockQuantity,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Stock quantity (leave blank if untracked)',
                    ),
                    validator: (value) {
                      final stock = value?.trim() ?? '';
                      if (stock.isEmpty) return null;
                      final quantity = int.tryParse(stock);
                      return quantity == null || quantity < 0
                          ? 'Enter a whole number greater than or equal to zero.'
                          : null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: widget.categories
                        .map((category) => DropdownMenuItem(
                              value: category['name'] as String,
                              child: Text(category['label'] as String),
                            ))
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _category = value);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _imagePath,
                    decoration: const InputDecoration(
                      labelText: 'Image URL or storage path (optional)',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Available to order'),
                    value: _available,
                    onChanged: (value) => setState(() => _available = value),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
        ],
      );
}

class _RecipeDraft {
  _RecipeDraft({this.ingredientId, double? quantity})
      : quantity = TextEditingController(
          text: quantity == null ? '' : quantity.toString(),
        );

  int? ingredientId;
  final TextEditingController quantity;

  void dispose() => quantity.dispose();
}

class _CookieFlavorRecipeEditor extends StatefulWidget {
  const _CookieFlavorRecipeEditor({
    required this.service,
    required this.inventoryService,
  });

  final BakeryService service;
  final InventoryService inventoryService;

  @override
  State<_CookieFlavorRecipeEditor> createState() =>
      _CookieFlavorRecipeEditorState();
}

class _CookieFlavorRecipeEditorState extends State<_CookieFlavorRecipeEditor> {
  final _formKey = GlobalKey<FormState>();
  List<String> _flavors = const [];
  List<Ingredient> _ingredients = const [];
  final Map<String, List<_RecipeDraft>> _drafts = {};
  String? _selectedFlavor;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  List<_RecipeDraft> get _activeDrafts =>
      _drafts.putIfAbsent(_selectedFlavor!, () => <_RecipeDraft>[]);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final recipe in _drafts.values.expand((rows) => rows)) {
      recipe.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        widget.service.fetchCookieFlavors(),
        widget.inventoryService.fetchIngredients(),
        widget.service.fetchCookieFlavorRecipes(),
      ]);
      final flavors = results[0] as List<String>;
      final recipes = results[2] as Map<String, List<ProductRecipe>>;
      if (!mounted) return;
      setState(() {
        _flavors = flavors;
        _ingredients = results[1] as List<Ingredient>;
        _selectedFlavor = flavors.isEmpty ? null : flavors.first;
        for (final entry in recipes.entries) {
          _drafts[entry.key] = [
            for (final recipe in entry.value)
              _RecipeDraft(
                ingredientId: recipe.ingredientId,
                quantity: recipe.quantityPerProduct,
              ),
          ];
        }
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = friendlyServiceError(error);
        });
      }
    }
  }

  Future<void> _save() async {
    if (_selectedFlavor == null || !_formKey.currentState!.validate()) return;
    final drafts = _activeDrafts;
    final ids = drafts.map((draft) => draft.ingredientId).toList();
    if (ids.toSet().length != ids.length) {
      setState(() => _error = 'Choose each ingredient only once per recipe.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.saveCookieFlavorRecipes(
        _selectedFlavor!,
        drafts
            .map((recipe) => (
                  ingredientId: recipe.ingredientId!,
                  quantityPerProduct: double.parse(recipe.quantity.text),
                ))
            .toList(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_selectedFlavor!} recipe saved.')),
        );
        setState(() => _saving = false);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyServiceError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Cookie flavor recipes'),
        content: SizedBox(
          width: 500,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null && _flavors.isEmpty
                  ? Text(_error!)
                  : _flavors.isEmpty
                      ? const Text('No cookie flavors are configured.')
                      : _ingredients.isEmpty
                          ? const Text(
                              'Add ingredients in Inventory before setting recipes.',
                            )
                          : SingleChildScrollView(
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    DropdownButtonFormField<String>(
                                      initialValue: _selectedFlavor,
                                      decoration: const InputDecoration(
                                        labelText: 'Cookie flavor',
                                      ),
                                      items: _flavors
                                          .map((flavor) =>
                                              DropdownMenuItem<String>(
                                                value: flavor,
                                                child: Text(flavor),
                                              ))
                                          .toList(),
                                      onChanged: _saving
                                          ? null
                                          : (flavor) => setState(
                                                () => _selectedFlavor = flavor,
                                              ),
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Text(
                                      'The selected flavors are divided evenly across a custom box; extra pieces go to the first flavors.',
                                      style: AppText.muted,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    for (final recipe in _activeDrafts)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: AppSpacing.sm,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              flex: 3,
                                              child:
                                                  DropdownButtonFormField<int>(
                                                initialValue: _ingredients.any(
                                                        (ingredient) =>
                                                            ingredient.id ==
                                                            recipe.ingredientId)
                                                    ? recipe.ingredientId
                                                    : null,
                                                isExpanded: true,
                                                decoration:
                                                    const InputDecoration(
                                                  labelText: 'Ingredient',
                                                ),
                                                items: _ingredients
                                                    .map((ingredient) =>
                                                        DropdownMenuItem<int>(
                                                          value: ingredient.id,
                                                          child: Text(
                                                            '${ingredient.name} (${ingredient.unit})',
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                          ),
                                                        ))
                                                    .toList(),
                                                validator: (value) => value ==
                                                        null
                                                    ? 'Choose an ingredient.'
                                                    : null,
                                                onChanged: _saving
                                                    ? null
                                                    : (value) => setState(
                                                          () => recipe
                                                                  .ingredientId =
                                                              value,
                                                        ),
                                              ),
                                            ),
                                            const SizedBox(
                                                width: AppSpacing.xs),
                                            Expanded(
                                              flex: 2,
                                              child: TextFormField(
                                                controller: recipe.quantity,
                                                keyboardType:
                                                    const TextInputType
                                                        .numberWithOptions(
                                                  decimal: true,
                                                ),
                                                decoration:
                                                    const InputDecoration(
                                                  labelText: 'Qty / cookie',
                                                ),
                                                validator: (value) {
                                                  final amount =
                                                      double.tryParse(
                                                          value ?? '');
                                                  return amount == null ||
                                                          amount <= 0
                                                      ? 'Enter a positive amount.'
                                                      : null;
                                                },
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: 'Remove recipe row',
                                              onPressed: _saving
                                                  ? null
                                                  : () => setState(() {
                                                        _activeDrafts
                                                            .remove(recipe);
                                                        recipe.dispose();
                                                      }),
                                              icon: const Icon(Icons.close),
                                            ),
                                          ],
                                        ),
                                      ),
                                    TextButton.icon(
                                      onPressed: _saving
                                          ? null
                                          : () => setState(() {
                                                _activeDrafts.add(_RecipeDraft(
                                                  ingredientId:
                                                      _ingredients.first.id,
                                                ));
                                              }),
                                      icon: const Icon(Icons.add),
                                      label: const Text('Add ingredient'),
                                    ),
                                    if (_error != null)
                                      Text(
                                        _error!,
                                        style: const TextStyle(
                                          color: AppColors.danger,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Done'),
          ),
          FilledButton(
            onPressed: _saving || _loading || _flavors.isEmpty ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save recipe'),
          ),
        ],
      );
}

class _PanelMessage extends StatelessWidget {
  const _PanelMessage({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center, style: AppText.muted),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      );
}

String _money(double amount) => NumberFormat.currency(
      locale: 'en_PH',
      symbol: '₱',
      decimalDigits: amount % 1 == 0 ? 0 : 2,
    ).format(amount);

String _paymentLabel(String method) {
  switch (method) {
    case 'ewallet':
      return 'E-Wallet';
    case 'card':
      return 'Card';
    default:
      return 'Cash';
  }
}

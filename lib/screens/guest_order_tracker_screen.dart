import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../utils/order_ticket.dart';
import '../widgets/artisan_backdrop.dart';
import '../widgets/content_container.dart';
import '../widgets/delivery_map_tracker.dart';
import '../widgets/status_pill.dart';

const String kRecentGuestOrdersKey = 'millie_recent_guest_orders';

/// Persists a lightweight snapshot of a guest order on this device so guests
/// can immediately view & track their order after checkout.
Future<void> saveRecentGuestOrder({
  required int orderId,
  required String contact,
  required String customerName,
  required double total,
  required String fulfillmentMethod,
  String? deliveryZoneName,
  String? customerAddress,
  String? deliveryDate,
  String? deliveryTime,
  required List<Map<String, dynamic>> items,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final existingRaw = prefs.getStringList(kRecentGuestOrdersKey) ?? const [];
    final entry = jsonEncode({
      'id': orderId,
      'contact': contact.trim(),
      'customer_name': customerName.trim(),
      'status': 'Pending',
      'total': total,
      'subtotal': total,
      'fulfillment_method': fulfillmentMethod,
      'delivery_zone_name': deliveryZoneName,
      'customer_address': customerAddress,
      'delivery_date': deliveryDate,
      'delivery_time': deliveryTime,
      'created_at': DateTime.now().toIso8601String(),
      'order_items': items,
    });
    final deduped = existingRaw.where((raw) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        return decoded['id'] != orderId;
      } catch (_) {
        return true;
      }
    }).toList();
    deduped.insert(0, entry);
    await prefs.setStringList(
      kRecentGuestOrdersKey,
      deduped.take(6).toList(),
    );
  } catch (_) {
    // Non-fatal storage error.
  }
}

class GuestOrderTrackerScreen extends ConsumerStatefulWidget {
  const GuestOrderTrackerScreen({
    super.key,
    this.initialOrderId,
  });

  final int? initialOrderId;

  @override
  ConsumerState<GuestOrderTrackerScreen> createState() =>
      _GuestOrderTrackerScreenState();
}

class _GuestOrderTrackerScreenState
    extends ConsumerState<GuestOrderTrackerScreen> {
  final _orderIdController = TextEditingController();
  final _contactController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  List<Map<String, dynamic>> _recentSnapshots = const [];
  BakeryOrder? _order;
  bool _loading = false;
  bool _showingLocalFallback = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialOrderId != null) {
      _orderIdController.text =
          widget.initialOrderId!.toString().padLeft(4, '0');
    }
    _loadRecent();
  }

  @override
  void dispose() {
    _orderIdController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawList = prefs.getStringList(kRecentGuestOrdersKey) ?? const [];
      final parsed = <Map<String, dynamic>>[];
      for (final raw in rawList) {
        try {
          parsed.add(jsonDecode(raw) as Map<String, dynamic>);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _recentSnapshots = parsed);

      // Auto-load the requested or most recent guest order from this device.
      if (parsed.isNotEmpty) {
        final match = widget.initialOrderId != null
            ? parsed.firstWhere(
                (e) => (e['id'] as num?)?.toInt() == widget.initialOrderId,
                orElse: () => parsed.first,
              )
            : parsed.first;
        _selectRecent(match);
      }
    } catch (_) {}
  }

  Future<void> _selectRecent(Map<String, dynamic> snapshot) async {
    final id = (snapshot['id'] as num?)?.toInt();
    final contact = snapshot['contact'] as String? ?? '';
    if (id == null) return;
    _orderIdController.text = id.toString().padLeft(4, '0');
    _contactController.text = contact;
    await _lookup(fallbackSnapshot: snapshot);
  }

  Future<void> _lookup({Map<String, dynamic>? fallbackSnapshot}) async {
    final orderId = parseOrderTicket(_orderIdController.text);
    final contact = _contactController.text.trim();
    if (orderId == null) {
      setState(() {
        _error = 'Enter a valid Order Ticket (e.g. MM-0010 or 10).';
      });
      return;
    }

    final service = ref.read(bakeryServiceProvider);
    setState(() {
      _loading = true;
      _error = null;
      _showingLocalFallback = false;
    });

    try {
      BakeryOrder? live;
      if (service != null) {
        live = await service.lookupGuestOrder(
          orderId: orderId,
          contact: contact.isEmpty ? null : contact,
        );
      }
      if (!mounted) return;
      if (live != null) {
        setState(() {
          _order = live;
          _loading = false;
        });
        return;
      }
      if (fallbackSnapshot != null) {
        setState(() {
          _order = BakeryOrder.fromMap(fallbackSnapshot);
          _showingLocalFallback = true;
          _loading = false;
        });
        return;
      }
      setState(() {
        _order = null;
        _loading = false;
        _error =
            'We couldn’t find ticket ${formatOrderTicket(orderId)}. Double-check the ticket code.';
      });
    } catch (error) {
      if (!mounted) return;
      if (fallbackSnapshot != null) {
        setState(() {
          _order = BakeryOrder.fromMap(fallbackSnapshot);
          _showingLocalFallback = true;
          _loading = false;
        });
      } else {
        setState(() {
          _loading = false;
          _error = friendlyServiceError(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to storefront',
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Track Your Order'),
        actions: [
          if (order != null)
            IconButton(
              tooltip: 'Refresh status',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: _loading ? null : () => _lookup(),
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: ArtisanBackdrop(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          child: ContentContainer(
            maxWidth: 820,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Lookup Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Track by Order Ticket',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'No account needed — enter your Order Ticket (e.g. MM-0010) to check live status and delivery progress.',
                            style: AppText.muted.copyWith(fontSize: 13),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final wide = constraints.maxWidth >= 560;
                              final idField = TextFormField(
                                controller: _orderIdController,
                                keyboardType: TextInputType.number,
                                onChanged: (val) {
                                  final cleaned = val
                                      .toUpperCase()
                                      .replaceFirst(RegExp(r'^MM-?'), '')
                                      .replaceFirst(RegExp(r'^#'), '');
                                  if (cleaned != val) {
                                    _orderIdController.value = TextEditingValue(
                                      text: cleaned,
                                      selection: TextSelection.collapsed(
                                        offset: cleaned.length,
                                      ),
                                    );
                                  }
                                },
                                decoration: const InputDecoration(
                                  labelText: 'Order Ticket',
                                  prefixText: 'MM-',
                                  prefixStyle: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                  hintText: '0010',
                                  prefixIcon: Icon(
                                    Icons.confirmation_number_outlined,
                                  ),
                                ),
                                onFieldSubmitted: (_) => _lookup(),
                              );
                              final contactField = TextFormField(
                                controller: _contactController,
                                decoration: const InputDecoration(
                                  labelText: 'Phone or email (optional)',
                                  hintText: '0917 123 4567 or you@email.com',
                                  prefixIcon: Icon(Icons.contact_phone_outlined),
                                ),
                                onFieldSubmitted: (_) => _lookup(),
                              );
                              final submitBtn = FilledButton.icon(
                                onPressed: _loading ? null : () => _lookup(),
                                icon: _loading
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.search, size: 18),
                                label: const Text('Track'),
                              );

                              if (wide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    SizedBox(width: 180, child: idField),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(child: contactField),
                                    const SizedBox(width: AppSpacing.md),
                                    SizedBox(height: 52, child: submitBtn),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  idField,
                                  const SizedBox(height: AppSpacing.sm),
                                  contactField,
                                  const SizedBox(height: AppSpacing.md),
                                  submitBtn,
                                ],
                              );
                            },
                          ),
                          if (_recentSnapshots.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Recent on this device:',
                                  style: AppText.muted.copyWith(fontSize: 12),
                                ),
                                for (final snap in _recentSnapshots)
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.confirmation_number_outlined,
                                      size: 15,
                                    ),
                                    label: Text(
                                      formatOrderTicket(
                                        (snap['id'] as num).toInt(),
                                      ),
                                    ),
                                    onPressed: () => _selectRecent(snap),
                                  ),
                              ],
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.flashErrorBg,
                                borderRadius: AppRadius.inputAll,
                                border: Border.all(
                                  color: AppColors.danger.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),

                if (order != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Card(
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
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        formatOrderTicket(order.id),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              fontFeatures: const [
                                                FontFeature.tabularFigures()
                                              ],
                                            ),
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        tooltip: 'Copy ticket code',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () {
                                          final code =
                                              formatOrderTicket(order.id);
                                          Clipboard.setData(
                                            ClipboardData(text: code),
                                          );
                                          ScaffoldMessenger.of(context)
                                            ..hideCurrentSnackBar()
                                            ..showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Copied ticket $code',
                                                ),
                                              ),
                                            );
                                        },
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          size: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${order.customerName} · ${DateFormat('MMM d, yyyy · h:mm a').format(order.createdAt.toLocal())}',
                                    style: AppText.muted,
                                  ),
                                ],
                              ),
                              StatusPill(order.status),
                            ],
                          ),
                          if (_showingLocalFallback) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Showing saved order receipt from this device. Tap refresh once live guest tracking is enabled on the server.',
                              style: AppText.muted.copyWith(fontSize: 12),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.md),
                          _GuestProgressBar(
                            status: order.status,
                            isPickup: order.fulfillmentMethod == 'pickup',
                            cancellationReason: order.cancellationReason,
                            cancelledBy: order.cancelledBy,
                          ),
                          if (order.status != 'Cancelled') ...[
                            const SizedBox(height: AppSpacing.md),
                            DeliveryMapTracker(
                              status: order.status,
                              isPickup: order.fulfillmentMethod == 'pickup',
                              deliveryZoneName: order.deliveryZoneName,
                              customerAddress: order.customerAddress,
                            ),
                          ],
                          const Divider(height: AppSpacing.xl),
                          for (final item in order.items)
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: AppSpacing.xs),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                        '${item.quantity} × ${item.name}'),
                                  ),
                                  Text(
                                    NumberFormat.currency(
                                      locale: 'en_PH',
                                      symbol: '₱',
                                      decimalDigits:
                                          item.total % 1 == 0 ? 0 : 2,
                                    ).format(item.total),
                                    style: const TextStyle(
                                      fontFeatures: [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: AppSpacing.xl),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Total',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                NumberFormat.currency(
                                  locale: 'en_PH',
                                  symbol: '₱',
                                  decimalDigits: order.total % 1 == 0 ? 0 : 2,
                                ).format(order.total),
                                style: AppText.price.copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GuestProgressBar extends StatelessWidget {
  const _GuestProgressBar({
    required this.status,
    required this.isPickup,
    this.cancellationReason,
    this.cancelledBy,
  });

  final String status;
  final bool isPickup;
  final String? cancellationReason;
  final String? cancelledBy;

  int get _step {
    final lower = status.trim().toLowerCase();
    if (lower.contains('cancel')) return -1;
    if (lower.contains('complete') ||
        lower.contains('deliver') ||
        lower.contains('picked')) {
      return 3;
    }
    if (lower.contains('ready') || lower.contains('out for')) return 2;
    if (lower.contains('bak') ||
        lower.contains('prepar') ||
        lower.contains('receiv') ||
        lower.contains('confirm')) {
      return 1;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final current = _step;
    if (current < 0) {
      final reason = cancellationReason?.trim();
      final msg = reason != null && reason.isNotEmpty
          ? 'Cancelled${cancelledBy == 'customer' ? ' by you' : ' by bakery'} · $reason'
          : 'This order was cancelled.';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.08),
          borderRadius: AppRadius.inputAll,
        ),
        child: Text(
          msg,
          style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
        ),
      );
    }
    final steps = [
      'Pending',
      'Baking',
      isPickup ? 'Ready' : 'On the way',
      isPickup ? 'Picked up' : 'Delivered',
    ];
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++)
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
                        color:
                            i <= current ? AppColors.accent : AppColors.surface,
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
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight:
                        i == current ? FontWeight.w600 : FontWeight.w400,
                    color: i <= current ? AppColors.text : AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

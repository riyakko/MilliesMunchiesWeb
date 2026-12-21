import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../features/auth/auth_controller.dart';
import '../features/cart/cart_controller.dart';
import '../models/checkout_voucher.dart';
import '../models/delivery_zone.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../widgets/artisan_backdrop.dart';
import '../widgets/checkout_voucher_selector.dart';
import '../widgets/success_check_dialog.dart';
import 'guest_order_tracker_screen.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _addressController;
  late final TextEditingController _notesController;
  late DateTime _deliveryDate;
  String? _deliveryTime;
  String _paymentMethod = 'cash';
  List<String> _deliverySlots = const [];
  List<DeliveryZone> _deliveryZones = const [];
  String _pickupInstructions = 'Please collect your order from the bakery.';
  String _fulfillmentMethod = 'delivery';
  int? _selectedDeliveryZoneId;
  bool _saveAddress = true;
  bool _loadingSlots = true;
  bool _submitting = false;
  String? _errorMessage;
  CheckoutVoucher? _selectedVoucher;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(authControllerProvider).profile;
    _nameController = TextEditingController(text: profile?.username ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
    _emailController = TextEditingController(
      text: profile?.email.isNotEmpty == true
          ? profile!.email
          : ref.read(authControllerProvider).user?.email ?? '',
    );
    _addressController = TextEditingController(text: profile?.address ?? '');
    _notesController = TextEditingController();
    _deliveryDate = DateTime.now().add(const Duration(days: 2));
    while (_deliveryDate.weekday == DateTime.sunday) {
      _deliveryDate = _deliveryDate.add(const Duration(days: 1));
    }
    _loadFulfillmentOptions();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _addressController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadFulfillmentOptions() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loadingSlots = false;
        _errorMessage = 'Online ordering is not configured on this device.';
      });
      return;
    }
    try {
      final results = await Future.wait([
        service.fetchDeliverySlots(),
        service.fetchDeliveryZones(),
        service.fetchPickupInstructions(),
      ]);
      if (!mounted) return;
      final slots = results[0] as List<String>;
      final zones = results[1] as List<DeliveryZone>;
      setState(() {
        _deliverySlots = slots;
        _deliveryTime = slots.isEmpty ? null : slots.first;
        _deliveryZones = zones;
        _selectedDeliveryZoneId = zones.isEmpty ? null : zones.first.id;
        _pickupInstructions = results[2] as String;
        if (zones.isEmpty) _fulfillmentMethod = 'pickup';
        _loadingSlots = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingSlots = false;
          _errorMessage = friendlyServiceError(error);
        });
      }
    }
  }

  Future<void> _selectDate() async {
    final today = DateTime.now();
    final firstDate = DateTime(today.year, today.month, today.day)
        .add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: _deliveryDate,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 29)),
      selectableDayPredicate: (value) => value.weekday != DateTime.sunday,
    );
    if (date != null) setState(() => _deliveryDate = date);
  }

  Future<void> _placeOrder(Map<String, CartLine> cart) async {
    if (!_formKey.currentState!.validate()) return;
    if (_deliverySlots.isEmpty || _deliveryTime == null) {
      setState(() => _errorMessage = 'No delivery times are available yet.');
      return;
    }
    if (_fulfillmentMethod == 'delivery' && _selectedDeliveryZoneId == null) {
      setState(() => _errorMessage = 'Choose a delivery area to continue.');
      return;
    }
    final service = ref.read(bakeryServiceProvider);
    final auth = ref.read(authControllerProvider);
    if (service == null) {
      setState(() => _errorMessage = 'Online ordering is not configured.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      if (_fulfillmentMethod == 'delivery' &&
          _saveAddress &&
          auth.profile != null &&
          _addressController.text.trim() != auth.profile!.address) {
        final saved =
            await ref.read(authControllerProvider.notifier).updateProfile(
                  username: auth.profile!.username,
                  phone: _phoneController.text,
                  address: _addressController.text,
                );
        if (!saved) {
          setState(() {
            _submitting = false;
            _errorMessage = ref.read(authControllerProvider).errorMessage ??
                'The address could not be saved to your profile.';
          });
          return;
        }
      }

      final items = <Map<String, dynamic>>[];
      final customBoxes = <Map<String, dynamic>>[];
      for (final line in cart.values) {
        final productId = int.tryParse(line.id);
        if (productId != null) {
          items.add({'product_id': productId, 'qty': line.quantity});
        } else if (line.boxSize != null) {
          for (var index = 0; index < line.quantity; index++) {
            customBoxes.add({
              'box_size': line.boxSize,
              'flavors': line.flavors,
            });
          }
        }
      }
      final snapshotItems = [
        for (final line in cart.values)
          {
            'product_name': line.name,
            'quantity': line.quantity,
            'price': line.price,
            'line_total': line.price * line.quantity,
          },
      ];
      final subtotalVal = cart.values.fold<double>(
        0,
        (total, line) => total + line.price * line.quantity,
      );
      final deliveryFeeVal = _selectedDeliveryFee;
      final discountVal = auth.isAuthenticated
          ? (_selectedVoucher?.discountFor(
                subtotalVal,
                deliveryFee: deliveryFeeVal,
              ) ??
              0)
          : 0.0;
      final orderTotal =
          (subtotalVal + deliveryFeeVal - discountVal).clamp(0, double.infinity).toDouble();
      final selectedZone = _deliveryZones
          .where((z) => z.id == _selectedDeliveryZoneId)
          .firstOrNull;
      final normalizedPhone =
          AuthController.normalizePhoneNumber(_phoneController.text) ??
              _phoneController.text.trim();
      final orderId = await service.placeOrder(
        items: items,
        customBoxes: customBoxes,
        customerName: _nameController.text.trim(),
        customerPhone: normalizedPhone,
        customerAddress: _fulfillmentMethod == 'pickup'
            ? _pickupInstructions
            : _addressController.text.trim(),
        deliveryDate: DateFormat('yyyy-MM-dd').format(_deliveryDate),
        deliveryTime: _deliveryTime!,
        paymentMethod: _paymentMethod,
        customerEmail: _emailController.text.trim(),
        deliveryNotes: _notesController.text.trim(),
        voucherCode: auth.isAuthenticated ? _selectedVoucher?.code : null,
        fulfillmentMethod: _fulfillmentMethod,
        deliveryZoneId: _selectedDeliveryZoneId,
      );
      if (!auth.isAuthenticated) {
        await saveRecentGuestOrder(
          orderId: orderId,
          contact: normalizedPhone.isNotEmpty
              ? normalizedPhone
              : _emailController.text.trim(),
          customerName: _nameController.text.trim(),
          total: orderTotal,
          fulfillmentMethod: _fulfillmentMethod,
          deliveryZoneName: selectedZone?.name,
          customerAddress: _addressController.text.trim(),
          deliveryDate: DateFormat('yyyy-MM-dd').format(_deliveryDate),
          deliveryTime: _deliveryTime,
          items: snapshotItems,
        );
      }
      ref.read(cartControllerProvider.notifier).clear();
      if (mounted) {
        final viewOrders = await showOrderSuccessDialog(
          context,
          isAuthenticated: auth.isAuthenticated,
          orderId: orderId,
        );
        if (mounted) {
          if (viewOrders) {
            context.go(
              auth.isAuthenticated ? '/orders' : '/track-order?id=$orderId',
            );
          } else {
            context.go('/');
          }
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = friendlyServiceError(error);
        });
      }
    }
  }

  void _prefillProfile(AuthSessionState auth) {
    final profile = auth.profile;
    if (profile == null) return;
    if (_nameController.text.trim().isEmpty) {
      _nameController.text = profile.username;
    }
    if (_phoneController.text.trim().isEmpty) {
      _phoneController.text = profile.phone ?? '';
    }
    if (_emailController.text.trim().isEmpty) {
      _emailController.text =
          profile.email.isNotEmpty ? profile.email : auth.user?.email ?? '';
    }
    if (_addressController.text.trim().isEmpty) {
      _addressController.text = profile.address ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final service = ref.watch(bakeryServiceProvider);
    ref.listen<AuthSessionState>(authControllerProvider, (_, next) {
      if (next.isAuthenticated) _prefillProfile(next);
    });
    final subtotal = cart.values.fold<double>(
      0,
      (total, line) => total + line.price * line.quantity,
    );
    final deliveryFee = _selectedDeliveryFee;
    final adjustedDiscount = _selectedVoucher?.discountFor(
          subtotal,
          deliveryFee: deliveryFee,
        ) ??
        0;
    final total = subtotal + deliveryFee - adjustedDiscount;

    final canPlaceOrder = !_submitting &&
        !_loadingSlots &&
        (_fulfillmentMethod != 'delivery' || _selectedDeliveryZoneId != null);

    Widget buildHeader() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Schedule your fresh-baked order',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Choose how you’ll pay, then confirm where and when your order should arrive.',
              style: AppText.muted,
            ),
          ],
        );

    Widget buildVoucherCard() => CheckoutVoucherSelector(
          key: ValueKey(auth.user?.id ?? 'guest-vouchers'),
          service: service,
          userId: auth.isAuthenticated ? auth.user?.id : null,
          subtotal: subtotal,
          deliveryFee: deliveryFee,
          fulfillmentMethod: _fulfillmentMethod,
          deliveryZoneId: _selectedDeliveryZoneId,
          selectedVoucher: _selectedVoucher,
          onChanged: (voucher) => setState(() => _selectedVoucher = voucher),
        );

    Widget buildSummaryWithAction() => _orderSummary(
          cart,
          subtotal,
          deliveryFee: deliveryFee,
          discount: adjustedDiscount,
          total: total,
          errorMessage: _errorMessage,
          canPlaceOrder: canPlaceOrder,
          onPlaceOrder: () => _placeOrder(cart),
          accountCaption: auth.isAuthenticated
              ? 'Signed in as ${auth.profile?.username ?? auth.user?.email ?? 'Customer'}'
              : 'Checking out as a guest',
        );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back to menu',
          onPressed: () => context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Payment & Delivery'),
      ),
      body: ArtisanBackdrop(
        child: cart.isEmpty
            ? Center(child: _emptyCart())
            : Form(
              key: _formKey,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 960;
                  if (!wide) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: ListView(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          children: [
                            buildHeader(),
                            const SizedBox(height: AppSpacing.lg),
                            _deliveryDetails(auth.isAuthenticated),
                            const SizedBox(height: AppSpacing.lg),
                            _paymentDetails(),
                            const SizedBox(height: AppSpacing.lg),
                            buildVoucherCard(),
                            const SizedBox(height: AppSpacing.lg),
                            buildSummaryWithAction(),
                            const SizedBox(height: AppSpacing.xl),
                          ],
                        ),
                      ),
                    );
                  }

                  // Desktop 2-column checkout: independently scrollable form on
                  // the left + sticky live Order Summary & Place Order on right.
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1160),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.xl,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 7,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.xl,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    buildHeader(),
                                    const SizedBox(height: AppSpacing.xl),
                                    _deliveryDetails(auth.isAuthenticated),
                                    const SizedBox(height: AppSpacing.lg),
                                    _paymentDetails(),
                                    const SizedBox(height: AppSpacing.lg),
                                    buildVoucherCard(),
                                    const SizedBox(height: AppSpacing.xl),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xl),
                            Expanded(
                              flex: 5,
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppSpacing.xl,
                                ),
                                child: buildSummaryWithAction(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
      ),
    );
  }

  double get _selectedDeliveryFee {
    for (final zone in _deliveryZones) {
      if (zone.id == _selectedDeliveryZoneId && zone.isActive) {
        return zone.fee;
      }
    }
    return 0;
  }

  Widget _deliveryDetails(bool isAuthenticated) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Customer details',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              RadioGroup<String>(
                groupValue: _fulfillmentMethod,
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _fulfillmentMethod = value;
                      if (value != 'delivery' &&
                          _selectedVoucher?.type ==
                              CheckoutVoucherType.freeDelivery) {
                        _selectedVoucher = null;
                      }
                    });
                  }
                },
                child: const Row(
                  children: [
                    Expanded(
                      child: RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'delivery',
                        title: Text('Delivery'),
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: 'pickup',
                        title: Text('Pickup'),
                      ),
                    ),
                  ],
                ),
              ),
              if (_fulfillmentMethod == 'delivery') ...[
                if (_deliveryZones.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Text(
                      'Delivery areas are not configured yet. Choose pickup or check back later.',
                      style: AppText.muted,
                    ),
                  )
                else
                  DropdownButtonFormField<int>(
                    initialValue: _selectedDeliveryZoneId,
                    decoration:
                        const InputDecoration(labelText: 'Delivery area'),
                    items: _deliveryZones
                        .map((zone) => DropdownMenuItem(
                              value: zone.id,
                              child: Text(
                                  '${zone.name} · ${_money(zone.fee)} delivery'),
                            ))
                        .toList(),
                    validator: (value) =>
                        value == null ? 'Choose a delivery area.' : null,
                    onChanged: (value) {
                      setState(() {
                        _selectedDeliveryZoneId = value;
                        if (_selectedVoucher?.type ==
                            CheckoutVoucherType.freeDelivery) {
                          _selectedVoucher = null;
                        }
                      });
                    },
                  ),
                const SizedBox(height: AppSpacing.md),
              ],
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (value) => (value?.trim().isEmpty ?? true)
                    ? 'Please enter your full name.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: '09XX XXX XXXX',
                ),
                validator: (value) {
                  final phone = value?.trim() ?? '';
                  if (phone.isEmpty) return 'Please enter your phone number.';
                  if (!AuthController.isValidMobileNumber(phone)) {
                    return 'Enter a valid mobile number (e.g. 0917 123 4567).';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email address (optional)',
                ),
                validator: (value) {
                  final email = value?.trim() ?? '';
                  if (email.isNotEmpty &&
                      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                    return 'Enter a valid email address.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              if (_fulfillmentMethod == 'delivery')
                TextFormField(
                  controller: _addressController,
                  textCapitalization: TextCapitalization.words,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Full delivery address',
                    hintText: 'House/unit, street, barangay, city, province',
                  ),
                  validator: (value) {
                    if (_fulfillmentMethod != 'delivery') return null;
                    final address = value?.trim() ?? '';
                    if (address.length < 10) {
                      return 'Please enter a complete delivery address.';
                    }
                    if (address.length > 255) {
                      return 'Address must be 255 characters or fewer.';
                    }
                    return null;
                  },
                )
              else
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.storefront_outlined),
                  title: const Text('Pickup instructions'),
                  subtitle: Text(_pickupInstructions),
                ),
              if (_fulfillmentMethod == 'delivery' && isAuthenticated) ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Save this address to my profile'),
                  value: _saveAddress,
                  onChanged: (value) =>
                      setState(() => _saveAddress = value ?? false),
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _notesController,
                maxLength: 255,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Order notes (optional)',
                ),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month_outlined),
                title: Text(_fulfillmentMethod == 'pickup'
                    ? 'Pickup date'
                    : 'Delivery date'),
                subtitle:
                    Text(DateFormat('EEE, MMM d, yyyy').format(_deliveryDate)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _selectDate,
              ),
              if (_loadingSlots)
                const LinearProgressIndicator()
              else if (_deliverySlots.isEmpty)
                const Text('No delivery times are available.')
              else
                DropdownButtonFormField<String>(
                  initialValue: _deliveryTime,
                  decoration: InputDecoration(
                    labelText: _fulfillmentMethod == 'pickup'
                        ? 'Pickup time'
                        : 'Delivery time',
                  ),
                  items: _deliverySlots
                      .map((slot) => DropdownMenuItem(
                            value: slot,
                            child: Text(slot),
                          ))
                      .toList(),
                  validator: (value) =>
                      value == null ? 'Choose a delivery time.' : null,
                  onChanged: (value) => setState(() => _deliveryTime = value),
                ),
            ],
          ),
        ),
      );

  Widget _paymentDetails() => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Mode of payment',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              RadioGroup<String>(
                groupValue: _paymentMethod,
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _paymentMethod = value);
                  }
                },
                child: Column(
                  children: [
                    for (final option in const [
                      _PaymentOption(
                        value: 'ewallet',
                        title: 'E-Wallet',
                        subtitle: 'GCash, Maya, or another supported wallet',
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                      _PaymentOption(
                        value: 'cash',
                        title: 'Cash',
                        subtitle: 'Pay when your order arrives or is picked up',
                        icon: Icons.payments_outlined,
                      ),
                      _PaymentOption(
                        value: 'card',
                        title: 'Card',
                        subtitle:
                            'Card payment arranged when your order is fulfilled',
                        icon: Icons.credit_card_outlined,
                      ),
                    ])
                      Card(
                        color: _paymentMethod == option.value
                            ? AppColors.surface
                            : AppColors.card,
                        child: RadioListTile<String>(
                          value: option.value,
                          secondary: Icon(option.icon, color: AppColors.accent),
                          title: Text(option.title),
                          subtitle: Text(option.subtitle),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Your selected payment mode is saved with the order. Online card processing is not enabled yet.',
                style: AppText.muted,
              ),
            ],
          ),
        ),
      );

  Widget _orderSummary(
    Map<String, CartLine> cart,
    double subtotal, {
    required double deliveryFee,
    required double discount,
    required double total,
    required String? errorMessage,
    required bool canPlaceOrder,
    required VoidCallback onPlaceOrder,
    required String accountCaption,
  }) {
    final itemCount = cart.values.fold<int>(0, (sum, l) => sum + l.quantity);
    const tabular = [FontFeature.tabularFigures()];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Order summary',
                    style: Theme.of(context).textTheme.titleLarge),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$itemCount ${itemCount == 1 ? 'treat' : 'treats'}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.accentDark,
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabular,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            for (final line in cart.values)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text('${line.quantity} × ${line.name}'),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      _money(line.price * line.quantity),
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontFeatures: tabular),
                    ),
                  ],
                ),
              ),
            const Divider(height: AppSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Subtotal', style: AppText.muted),
                Text(
                  _money(subtotal),
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontFeatures: tabular),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _fulfillmentMethod == 'pickup' ? 'Pickup' : 'Delivery fee',
                  style: AppText.muted,
                ),
                Text(
                  _fulfillmentMethod == 'pickup'
                      ? '₱0.00'
                      : _money(deliveryFee),
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontFeatures: tabular),
                ),
              ],
            ),
            if (discount > 0) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Voucher discount', style: AppText.muted),
                  Text(
                    '-${_money(discount)}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: const Color(0xFF2E6B47),
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabular,
                        ),
                  ),
                ],
              ),
            ],
            const Divider(height: AppSpacing.lg),
            Semantics(
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    _money(total),
                    style: AppText.price.copyWith(fontFeatures: tabular),
                  ),
                ],
              ),
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: AppSpacing.md),
              Semantics(
                liveRegion: true,
                child: _ErrorBanner(message: errorMessage),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: canPlaceOrder ? onPlaceOrder : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.lock_outline),
              label: Text(
                _submitting
                    ? 'Placing order…'
                    : 'Place order · ${_money(total)}',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              accountCaption,
              textAlign: TextAlign.center,
              style: AppText.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyCart() => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shopping_bag_outlined,
                size: 48, color: AppColors.gold),
            const SizedBox(height: AppSpacing.md),
            const Text('Your basket is empty.'),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Browse the menu'),
            ),
          ],
        ),
      );

  String _money(double amount) => NumberFormat.currency(
        locale: 'en_PH',
        symbol: '₱',
        decimalDigits: 2,
      ).format(amount);
}

class _PaymentOption {
  const _PaymentOption({
    required this.value,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String value;
  final String title;
  final String subtitle;
  final IconData icon;
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.1),
          borderRadius: AppRadius.inputAll,
        ),
        child: Text(
          message,
          style: const TextStyle(color: AppColors.danger),
        ),
      );
}

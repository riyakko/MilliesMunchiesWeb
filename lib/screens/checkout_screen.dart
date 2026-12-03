import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../features/auth/auth_controller.dart';
import '../features/cart/cart_controller.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late DateTime _deliveryDate;
  String? _deliveryTime;
  String _paymentMethod = 'cash';
  List<String> _deliverySlots = const [];
  bool _saveAddress = true;
  bool _loadingSlots = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(authControllerProvider).profile;
    _nameController = TextEditingController(text: profile?.username ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
    _addressController = TextEditingController(text: profile?.address ?? '');
    _deliveryDate = DateTime.now().add(const Duration(days: 2));
    while (_deliveryDate.weekday == DateTime.sunday) {
      _deliveryDate = _deliveryDate.add(const Duration(days: 1));
    }
    _loadDeliverySlots();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadDeliverySlots() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loadingSlots = false;
        _errorMessage = 'Online ordering is not configured on this device.';
      });
      return;
    }
    try {
      final slots = await service.fetchDeliverySlots();
      if (!mounted) return;
      setState(() {
        _deliverySlots = slots;
        _deliveryTime = slots.isEmpty ? null : slots.first;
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
    final service = ref.read(bakeryServiceProvider);
    final auth = ref.read(authControllerProvider);
    if (service == null || auth.profile == null) {
      setState(
          () => _errorMessage = 'Please sign in again before checking out.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      if (_saveAddress &&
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
      await service.placeOrder(
        items: items,
        customBoxes: customBoxes,
        customerName: _nameController.text.trim(),
        customerPhone: _phoneController.text,
        customerAddress: _addressController.text.trim(),
        deliveryDate: DateFormat('yyyy-MM-dd').format(_deliveryDate),
        deliveryTime: _deliveryTime!,
        paymentMethod: _paymentMethod,
      );
      ref.read(cartControllerProvider.notifier).clear();
      if (mounted) {
        context.go('/orders');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your order has been placed.')),
        );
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

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    final auth = ref.watch(authControllerProvider);
    final subtotal = cart.values.fold<double>(
      0,
      (total, line) => total + line.price * line.quantity,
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: cart.isEmpty
              ? _emptyCart()
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.xl),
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
                      const SizedBox(height: AppSpacing.xl),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final stacked = constraints.maxWidth < 720;
                          final details = _deliveryDetails();
                          final payment = _paymentDetails();
                          if (stacked) {
                            return Column(
                              children: [
                                details,
                                const SizedBox(height: AppSpacing.lg),
                                payment,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: details),
                              const SizedBox(width: AppSpacing.lg),
                              Expanded(child: payment),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _orderSummary(cart, subtotal),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        _ErrorBanner(message: _errorMessage!),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton.icon(
                        onPressed: _submitting || _loadingSlots
                            ? null
                            : () => _placeOrder(cart),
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
                          _submitting ? 'Placing order…' : 'Place order',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Signed in as ${auth.profile?.username ?? auth.user?.email ?? 'Customer'}',
                        textAlign: TextAlign.center,
                        style: AppText.muted,
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _deliveryDetails() => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Delivery details',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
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
                decoration: const InputDecoration(labelText: 'Phone number'),
                validator: (value) => (value?.trim().length ?? 0) > 40
                    ? 'Phone number must be 40 characters or fewer.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _addressController,
                textCapitalization: TextCapitalization.words,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Full delivery address',
                  hintText: 'House/unit, street, barangay, city, province',
                ),
                validator: (value) {
                  final address = value?.trim() ?? '';
                  if (address.length < 10) {
                    return 'Please enter a complete delivery address.';
                  }
                  if (address.length > 255) {
                    return 'Address must be 255 characters or fewer.';
                  }
                  return null;
                },
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Save this address to my profile'),
                value: _saveAddress,
                onChanged: (value) =>
                    setState(() => _saveAddress = value ?? false),
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('Shipping date'),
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
                  decoration: const InputDecoration(labelText: 'Shipping time'),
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

  Widget _orderSummary(Map<String, CartLine> cart, double subtotal) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Order summary',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              for (final line in cart.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('${line.quantity} × ${line.name}'),
                      ),
                      Text(_money(line.price * line.quantity)),
                    ],
                  ),
                ),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total', style: Theme.of(context).textTheme.titleMedium),
                  Text(_money(subtotal), style: AppText.price),
                ],
              ),
            ],
          ),
        ),
      );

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
        decimalDigits: amount % 1 == 0 ? 0 : 2,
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

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../models/checkout_voucher.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';

class CheckoutVoucherSelector extends StatefulWidget {
  const CheckoutVoucherSelector({
    super.key,
    required this.service,
    required this.userId,
    required this.subtotal,
    required this.deliveryFee,
    required this.fulfillmentMethod,
    required this.deliveryZoneId,
    required this.selectedVoucher,
    required this.onChanged,
  });

  final BakeryService? service;
  final String? userId;
  final double subtotal;
  final double deliveryFee;
  final String fulfillmentMethod;
  final int? deliveryZoneId;
  final CheckoutVoucher? selectedVoucher;
  final ValueChanged<CheckoutVoucher?> onChanged;

  @override
  State<CheckoutVoucherSelector> createState() =>
      _CheckoutVoucherSelectorState();
}

class _CheckoutVoucherSelectorState extends State<CheckoutVoucherSelector> {
  List<CheckoutVoucher> _vouchers = const [];
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadVouchers();
  }

  @override
  void didUpdateWidget(covariant CheckoutVoucherSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.subtotal != widget.subtotal ||
        oldWidget.deliveryFee != widget.deliveryFee ||
        oldWidget.fulfillmentMethod != widget.fulfillmentMethod ||
        oldWidget.deliveryZoneId != widget.deliveryZoneId) {
      _loadVouchers();
      if (widget.selectedVoucher != null &&
          !_isSelectedVoucherEligible(widget.selectedVoucher!)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              widget.selectedVoucher != null &&
              !_isSelectedVoucherEligible(widget.selectedVoucher!)) {
            widget.onChanged(null);
          }
        });
      }
    }
  }

  Future<void> _loadVouchers() async {
    final userId = widget.userId;
    if (userId == null) {
      setState(() {
        _vouchers = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    final service = widget.service;
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Vouchers are unavailable while online ordering is offline.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vouchers = await service.fetchEligibleVouchers(
        widget.subtotal,
        fulfillmentMethod: widget.fulfillmentMethod,
        deliveryZoneId: widget.deliveryZoneId,
      );
      if (!mounted) return;
      setState(() {
        _vouchers = vouchers;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = friendlyServiceError(error);
      });
    }
  }

  bool _isSelectedVoucherEligible(CheckoutVoucher voucher) =>
      voucher.isEligible(
        widget.subtotal,
        deliveryFee: widget.deliveryFee,
        fulfillmentMethod: widget.fulfillmentMethod,
      );

  @override
  Widget build(BuildContext context) {
    if (widget.userId == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Checkout vouchers',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Create an account or log in to unlock checkout vouchers.',
                style: AppText.muted,
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  TextButton(
                    onPressed: () => context.push('/login?redirect=%2F'),
                    child: const Text('Log in'),
                  ),
                  OutlinedButton(
                    onPressed: () => context.push('/signup?redirect=%2F'),
                    child: const Text('Create account'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Vouchers', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            if (_loading)
              const LinearProgressIndicator()
            else if (_error != null)
              Row(
                children: [
                  Expanded(child: Text(_error!, style: AppText.muted)),
                  TextButton(
                    onPressed: _loadVouchers,
                    child: const Text('Retry'),
                  ),
                ],
              )
            else if (_vouchers.isEmpty)
              Text('No eligible vouchers right now.', style: AppText.muted)
            else ...[
              RadioGroup<CheckoutVoucher>(
                groupValue: widget.selectedVoucher,
                onChanged: widget.onChanged,
                child: Column(
                  children: [
                    for (final voucher in _vouchers)
                      RadioListTile<CheckoutVoucher>(
                        contentPadding: EdgeInsets.zero,
                        value: voucher,
                        title:
                            Text('${voucher.code} · ${voucher.discountLabel}'),
                        subtitle: Text(
                          voucher.description ??
                              'Minimum spend ${_money(voucher.minimumOrderAmount)}',
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.selectedVoucher != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => widget.onChanged(null),
                    child: const Text('Remove voucher'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  String _money(double amount) => NumberFormat.currency(
        locale: 'en_PH',
        symbol: '₱',
        decimalDigits: 2,
      ).format(amount);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/checkout_voucher.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';

class AdminVoucherPanel extends ConsumerStatefulWidget {
  const AdminVoucherPanel({super.key});

  @override
  ConsumerState<AdminVoucherPanel> createState() => _AdminVoucherPanelState();
}

class _AdminVoucherPanelState extends ConsumerState<AdminVoucherPanel> {
  List<CheckoutVoucher> _vouchers = const [];
  Map<int, int> _redemptions = const {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Connect Supabase to manage vouchers.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        service.fetchManagedVouchers(),
        service.fetchVoucherRedemptionCounts(),
      ]);
      if (!mounted) return;
      setState(() {
        _vouchers = results[0] as List<CheckoutVoucher>;
        _redemptions = results[1] as Map<int, int>;
      });
    } catch (error) {
      if (mounted) setState(() => _error = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(bakeryServiceProvider);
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
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              Text(
                '${_vouchers.length} ${_vouchers.length == 1 ? 'voucher' : 'vouchers'}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  IconButton(
                    tooltip: 'Refresh vouchers',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
                  FilledButton.icon(
                    onPressed:
                        service == null ? null : () => _editVoucher(service),
                    icon: const Icon(Icons.add),
                    label: const Text('Add voucher'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: _loading
                ? ListView.separated(
                    itemCount: 3,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (_, __) => Container(
                      height: 76,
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
                            width: 170,
                            height: 14,
                            decoration: BoxDecoration(
                              color: AppColors.line.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: 210,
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
                    ? _VoucherMessage(message: _error!, onRetry: _load)
                    : _vouchers.isEmpty
                        ? const _VoucherMessage(
                            message:
                                'No vouchers yet. Create one to offer checkout discounts.',
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth >= 760) {
                                return SingleChildScrollView(
                                  child: Card(
                                    clipBehavior: Clip.antiAlias,
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          minWidth: constraints.maxWidth,
                                        ),
                                        child: DataTable(
                                          dataRowMinHeight: 60,
                                          dataRowMaxHeight: 72,
                                          columns: const [
                                            DataColumn(label: Text('Voucher')),
                                            DataColumn(label: Text('Discount')),
                                            DataColumn(
                                                label: Text('Eligibility')),
                                            DataColumn(label: Text('Usage')),
                                            DataColumn(label: Text('Status')),
                                            DataColumn(label: Text('')),
                                          ],
                                          rows: _vouchers.map((voucher) {
                                            final used =
                                                _redemptions[voucher.id] ?? 0;
                                            final statusColor = voucher.isActive
                                                ? AppColors.ok
                                                : AppColors.muted;
                                            return DataRow(cells: [
                                              DataCell(Column(
                                                mainAxisSize: MainAxisSize.min,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    voucher.code,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    voucher.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: AppText.muted
                                                        .copyWith(fontSize: 12),
                                                  ),
                                                ],
                                              )),
                                              DataCell(Text(
                                                voucher.discountLabel,
                                                style: const TextStyle(
                                                  fontFeatures: [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                ),
                                              )),
                                              DataCell(Text(
                                                'Min. ${_money(voucher.minimumOrderAmount)}',
                                                style: const TextStyle(
                                                  fontFeatures: [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                ),
                                              )),
                                              DataCell(Text(
                                                '$used${voucher.usageLimit == null ? '' : ' / ${voucher.usageLimit}'}',
                                                style: const TextStyle(
                                                  fontFeatures: [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                ),
                                              )),
                                              DataCell(
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: statusColor
                                                        .withValues(
                                                            alpha: 0.12),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            999),
                                                  ),
                                                  child: Text(
                                                    voucher.isActive
                                                        ? 'Active'
                                                        : 'Paused',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: statusColor,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              DataCell(IconButton(
                                                tooltip:
                                                    'Edit ${voucher.code}',
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 44,
                                                  minHeight: 44,
                                                ),
                                                onPressed: service == null
                                                    ? null
                                                    : () => _editVoucher(
                                                        service, voucher),
                                                icon: const Icon(
                                                    Icons.edit_outlined),
                                              )),
                                            ]);
                                          }).toList(),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return ListView.separated(
                                itemCount: _vouchers.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: AppSpacing.sm),
                                itemBuilder: (context, index) {
                                  final voucher = _vouchers[index];
                                  final used = _redemptions[voucher.id] ?? 0;
                                  return Card(
                                    child: ListTile(
                                      title: Text(
                                          '${voucher.code} · ${voucher.discountLabel}'),
                                      subtitle: Text(
                                        '${voucher.title} · $used used${voucher.usageLimit == null ? '' : ' of ${voucher.usageLimit}'} · ${voucher.isActive ? 'Active' : 'Paused'}',
                                      ),
                                      trailing: IconButton(
                                        tooltip: 'Edit ${voucher.code}',
                                        onPressed: service == null
                                            ? null
                                            : () =>
                                                _editVoucher(service, voucher),
                                        icon: const Icon(Icons.edit_outlined),
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
          ),
        ],
      ),
    ),
      ),
    );
  }

  Future<void> _editVoucher(
    BakeryService service, [
    CheckoutVoucher? voucher,
  ]) async {
    final draft = await showDialog<_VoucherDraft>(
      context: context,
      builder: (context) => _VoucherEditor(voucher: voucher),
    );
    if (draft == null) return;
    try {
      await service.saveVoucher(
        id: voucher?.id,
        code: draft.code,
        title: draft.title,
        description: draft.description,
        type: draft.type,
        value: draft.value,
        minimumOrderAmount: draft.minimumOrderAmount,
        startsAt: draft.startsAt,
        expiresAt: draft.expiresAt,
        isActive: draft.isActive,
        usageLimit: draft.usageLimit,
        perUserLimit: draft.perUserLimit,
      );
      await _load();
      if (mounted) _showMessage('Voucher saved.');
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  String _money(double amount) => NumberFormat.currency(
        locale: 'en_PH',
        symbol: '₱',
        decimalDigits: 2,
      ).format(amount);

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _VoucherDraft {
  const _VoucherDraft({
    required this.code,
    required this.title,
    required this.description,
    required this.type,
    required this.value,
    required this.minimumOrderAmount,
    required this.startsAt,
    required this.expiresAt,
    required this.isActive,
    required this.usageLimit,
    required this.perUserLimit,
  });

  final String code;
  final String title;
  final String? description;
  final CheckoutVoucherType type;
  final double value;
  final double minimumOrderAmount;
  final DateTime startsAt;
  final DateTime? expiresAt;
  final bool isActive;
  final int? usageLimit;
  final int perUserLimit;
}

class _VoucherEditor extends StatefulWidget {
  const _VoucherEditor({this.voucher});

  final CheckoutVoucher? voucher;

  @override
  State<_VoucherEditor> createState() => _VoucherEditorState();
}

class _VoucherEditorState extends State<_VoucherEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _value;
  late final TextEditingController _minimum;
  late final TextEditingController _usageLimit;
  late final TextEditingController _perUserLimit;
  late CheckoutVoucherType _type;
  late DateTime _startsAt;
  DateTime? _expiresAt;
  bool _isActive = true;

  @override
  void initState() {
    super.initState();
    final voucher = widget.voucher;
    _code = TextEditingController(text: voucher?.code ?? '');
    _title = TextEditingController(text: voucher?.title ?? '');
    _description = TextEditingController(text: voucher?.description ?? '');
    _value = TextEditingController(
      text: voucher == null
          ? ''
          : voucher.type == CheckoutVoucherType.freeDelivery
              ? '0'
              : voucher.value.toString(),
    );
    _minimum = TextEditingController(
        text: voucher?.minimumOrderAmount.toString() ?? '0');
    _usageLimit =
        TextEditingController(text: voucher?.usageLimit?.toString() ?? '');
    _perUserLimit =
        TextEditingController(text: voucher?.perUserLimit.toString() ?? '1');
    _type = voucher?.type ?? CheckoutVoucherType.percentage;
    _startsAt = voucher?.startsAt ?? DateTime.now();
    _expiresAt = voucher?.expiresAt;
    _isActive = voucher?.isActive ?? true;
  }

  @override
  void dispose() {
    _code.dispose();
    _title.dispose();
    _description.dispose();
    _value.dispose();
    _minimum.dispose();
    _usageLimit.dispose();
    _perUserLimit.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final current = start ? _startsAt : (_expiresAt ?? _startsAt);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _startsAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _startsAt.hour,
          _startsAt.minute,
        );
      } else {
        _expiresAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          23,
          59,
          59,
        );
      }
    });
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    if (_expiresAt != null && !_expiresAt!.isAfter(_startsAt)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expiry must be after the start date.')),
      );
      return;
    }
    Navigator.pop(
      context,
      _VoucherDraft(
        code: _code.text.trim(),
        title: _title.text.trim(),
        description:
            _description.text.trim().isEmpty ? null : _description.text.trim(),
        type: _type,
        value: _type == CheckoutVoucherType.freeDelivery
            ? 0
            : double.parse(_value.text),
        minimumOrderAmount: double.parse(_minimum.text),
        startsAt: _startsAt,
        expiresAt: _expiresAt,
        isActive: _isActive,
        usageLimit: int.tryParse(_usageLimit.text.trim()),
        perUserLimit: int.parse(_perUserLimit.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.voucher == null ? 'Add voucher' : 'Edit voucher'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(labelText: 'Code'),
                    validator: (value) {
                      final code = value?.trim() ?? '';
                      return code.length < 2 || code.length > 40
                          ? 'Enter a code between 2 and 40 characters.'
                          : null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: (value) => (value?.trim().isEmpty ?? true)
                        ? 'Enter a title.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _description,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<CheckoutVoucherType>(
                    initialValue: _type,
                    decoration:
                        const InputDecoration(labelText: 'Discount type'),
                    items: const [
                      DropdownMenuItem(
                        value: CheckoutVoucherType.percentage,
                        child: Text('Percentage'),
                      ),
                      DropdownMenuItem(
                        value: CheckoutVoucherType.fixed,
                        child: Text('Fixed amount'),
                      ),
                      DropdownMenuItem(
                        value: CheckoutVoucherType.freeDelivery,
                        child: Text('Free delivery'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _type = value;
                        if (_type == CheckoutVoucherType.freeDelivery) {
                          _value.text = '0';
                        } else if (_value.text == '0') {
                          _value.clear();
                        }
                      });
                    },
                  ),
                  if (_type != CheckoutVoucherType.freeDelivery) ...[
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _value,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _type == CheckoutVoucherType.percentage
                            ? 'Percentage off'
                            : 'Fixed discount (₱)',
                      ),
                      validator: (value) {
                        final number = double.tryParse(value ?? '');
                        if (number == null || number <= 0) {
                          return 'Enter a value greater than zero.';
                        }
                        if (_type == CheckoutVoucherType.percentage &&
                            number > 100) {
                          return 'Percentage cannot exceed 100.';
                        }
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _minimum,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Minimum order (₱)'),
                    validator: (value) {
                      final number = double.tryParse(value ?? '');
                      return number == null || number < 0
                          ? 'Enter a non-negative amount.'
                          : null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _pickDate(start: true),
                          child: Text(
                            'Starts ${DateFormat('MMM d, yyyy').format(_startsAt)}',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _pickDate(start: false),
                          child: Text(
                            _expiresAt == null
                                ? 'No expiry'
                                : 'Ends ${DateFormat('MMM d, yyyy').format(_expiresAt!)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _usageLimit,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Total uses (blank for unlimited)',
                    ),
                    validator: (value) {
                      final raw = value?.trim() ?? '';
                      final number = int.tryParse(raw);
                      return raw.isNotEmpty && (number == null || number < 1)
                          ? 'Enter a positive whole number.'
                          : null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _perUserLimit,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Uses per account',
                    ),
                    validator: (value) {
                      final number = int.tryParse(value ?? '');
                      return number == null || number < 1
                          ? 'Enter at least one use.'
                          : null;
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active at checkout'),
                    value: _isActive,
                    onChanged: (value) => setState(() => _isActive = value),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      );
}

class _VoucherMessage extends StatelessWidget {
  const _VoucherMessage({required this.message, this.onRetry});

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
              OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      );
}

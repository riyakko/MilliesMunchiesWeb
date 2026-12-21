import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// Prompts an admin or customer to pick or type a cancellation reason before
/// cancelling an order. Returns the formatted reason string, or `null` if the
/// user dismissed the dialog.
Future<String?> showCancelOrderDialog(
  BuildContext context, {
  required int orderId,
  required bool isAdmin,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _CancelOrderDialog(
      orderId: orderId,
      isAdmin: isAdmin,
    ),
  );
}

class _CancelOrderDialog extends StatefulWidget {
  const _CancelOrderDialog({
    required this.orderId,
    required this.isAdmin,
  });

  final int orderId;
  final bool isAdmin;

  @override
  State<_CancelOrderDialog> createState() => _CancelOrderDialogState();
}

class _CancelOrderDialogState extends State<_CancelOrderDialog> {
  static const _adminPresets = [
    'Out of ingredients',
    'Customer requested',
    'Delivery area unreachable',
    'Payment unverified',
    'Kitchen at capacity',
    'Other',
  ];

  static const _customerPresets = [
    'Changed my mind',
    'Ordered by mistake',
    'Need to change delivery time',
    'Incorrect items or address',
    'Other',
  ];

  final _noteController = TextEditingController();
  String? _selectedPreset;
  String? _errorText;

  List<String> get _presets =>
      widget.isAdmin ? _adminPresets : _customerPresets;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _confirm() {
    final preset = _selectedPreset;
    final note = _noteController.text.trim();
    if (preset == null && note.isEmpty) {
      setState(() => _errorText = 'Please pick a reason or write a short note.');
      return;
    }
    if (preset == 'Other' && note.isEmpty) {
      setState(() => _errorText = 'Please tell us the reason for cancelling.');
      return;
    }
    final reason = preset == null || preset == 'Other'
        ? note
        : note.isEmpty
            ? preset
            : '$preset — $note';
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.modal),
      ),
      title: Text('Cancel Order #${widget.orderId}?'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isAdmin
                    ? 'Select a reason — the customer will see this on their order status.'
                    : 'Let the bakery know why you’re cancelling this pending order.',
                style: AppText.muted.copyWith(fontSize: 13),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final preset in _presets)
                    ChoiceChip(
                      label: Text(preset),
                      selected: _selectedPreset == preset,
                      onSelected: (selected) => setState(() {
                        _selectedPreset = selected ? preset : null;
                        _errorText = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _noteController,
                maxLines: 2,
                maxLength: 240,
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: InputDecoration(
                  labelText: _selectedPreset == 'Other'
                      ? 'Reason for cancelling'
                      : 'Additional details (optional)',
                  hintText: widget.isAdmin
                      ? 'e.g. Restocking Belgian chocolate tomorrow'
                      : 'e.g. Switching to a 6-piece box instead',
                  errorText: _errorText,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Keep order'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: AppColors.card,
          ),
          onPressed: _confirm,
          child: const Text('Cancel order'),
        ),
      ],
    );
  }
}

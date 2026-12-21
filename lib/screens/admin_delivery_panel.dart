import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/delivery_zone.dart';
import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../widgets/delivery_map_tracker.dart';

class AdminDeliveryPanel extends ConsumerStatefulWidget {
  const AdminDeliveryPanel({super.key});

  @override
  ConsumerState<AdminDeliveryPanel> createState() => _AdminDeliveryPanelState();
}

class _AdminDeliveryPanelState extends ConsumerState<AdminDeliveryPanel> {
  final _pickupController = TextEditingController();
  List<DeliveryZone> _zones = const [];
  bool _loading = true;
  bool _savingPickup = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pickupController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Connect Supabase to configure fulfillment.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        service.fetchDeliveryZones(includeInactive: true),
        service.fetchPickupInstructions(),
      ]);
      if (!mounted) return;
      setState(() {
        _zones = results[0] as List<DeliveryZone>;
        _pickupController.text = results[1] as String;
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
          child: _loading
          ? ListView(
              children: [
                Container(
                  height: 196,
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: AppColors.line),
                  ),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 140,
                        height: 18,
                        decoration: BoxDecoration(
                          color: AppColors.line.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppColors.line.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Container(
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    border: Border.all(color: AppColors.line),
                  ),
                ),
              ],
            )
          : _error != null
              ? _PanelMessage(message: _error!, onRetry: _load)
              : ListView(
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Pickup details',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextFormField(
                              controller: _pickupController,
                              maxLines: 3,
                              maxLength: 500,
                              decoration: const InputDecoration(
                                labelText: 'Instructions shown at checkout',
                                hintText:
                                    'Pickup location and collection notes',
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton(
                                onPressed: service == null || _savingPickup
                                    ? null
                                    : _savePickup,
                                child: _savingPickup
                                    ? const SizedBox(
                                        height: 18,
                                        width: 18,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Text('Save pickup details'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.md,
                      children: [
                        Text(
                          'Delivery areas',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        FilledButton.icon(
                          onPressed:
                              service == null ? null : () => _editZone(service),
                          icon: const Icon(Icons.add),
                          label: const Text('Add area'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    // Quick-add Philippine (Luzon) regional presets
                    if (service != null)
                      _LuzonRegionQuickAdd(
                        existingZones: _zones,
                        onAddRegion: (region) async {
                          try {
                            await service.saveDeliveryZone(
                              name: region.name,
                              fee: region.suggestedFee,
                              description:
                                  '${region.regionGroup} · Est. ${region.etaLabel}',
                              isActive: true,
                            );
                            await _load();
                            if (mounted) {
                              _showMessage('Added ${region.name}.');
                            }
                          } catch (error) {
                            if (mounted) {
                              _showMessage(friendlyServiceError(error));
                            }
                          }
                        },
                      ),
                    const SizedBox(height: AppSpacing.sm),
                    if (_zones.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'No delivery areas configured. Customers can choose pickup until you add an area.',
                            style: AppText.muted,
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 900 ? 2 : 1;
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _zones.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              mainAxisExtent: 118,
                              crossAxisSpacing: AppSpacing.md,
                              mainAxisSpacing: AppSpacing.md,
                            ),
                            itemBuilder: (context, index) {
                              final zone = _zones[index];
                              return Card(
                                child: ListTile(
                                  title: Text(zone.name),
                                  subtitle: Text(
                                    '${_money(zone.fee)} delivery fee · ${zone.isActive ? 'Available' : 'Paused'}${zone.description == null ? '' : '\n${zone.description}'}',
                                  ),
                                  isThreeLine: zone.description != null,
                                  trailing: IconButton(
                                    tooltip: 'Edit ${zone.name}',
                                    onPressed: service == null
                                        ? null
                                        : () => _editZone(service, zone),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    const SizedBox(height: AppSpacing.lg),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Philippines (Luzon) delivery map preview',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Live OpenStreetMap route preview from Millie’s Kitchen to your configured Luzon delivery area.',
                              style: AppText.muted.copyWith(fontSize: 12.5),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            DeliveryMapTracker(
                              status: 'Out for delivery',
                              deliveryZoneName: _zones.isNotEmpty
                                  ? _zones.first.name
                                  : 'Metro Manila (NCR)',
                              height: 230,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    ),
      ),
    );
  }

  Future<void> _savePickup() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) return;
    if (_pickupController.text.trim().isEmpty) {
      _showMessage('Enter pickup instructions before saving.');
      return;
    }
    setState(() => _savingPickup = true);
    try {
      await service.updatePickupInstructions(_pickupController.text);
      if (mounted) _showMessage('Pickup details saved.');
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _savingPickup = false);
    }
  }

  Future<void> _editZone(BakeryService service, [DeliveryZone? zone]) async {
    final draft = await showDialog<_DeliveryZoneDraft>(
      context: context,
      builder: (context) => _DeliveryZoneEditor(zone: zone),
    );
    if (draft == null) return;
    try {
      await service.saveDeliveryZone(
        id: zone?.id,
        name: draft.name,
        description: draft.description,
        fee: draft.fee,
        isActive: draft.isActive,
      );
      await _load();
      if (mounted) _showMessage('Delivery area saved.');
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

class _DeliveryZoneDraft {
  const _DeliveryZoneDraft({
    required this.name,
    required this.description,
    required this.fee,
    required this.isActive,
  });

  final String name;
  final String? description;
  final double fee;
  final bool isActive;
}

class _DeliveryZoneEditor extends StatefulWidget {
  const _DeliveryZoneEditor({this.zone});

  final DeliveryZone? zone;

  @override
  State<_DeliveryZoneEditor> createState() => _DeliveryZoneEditorState();
}

class _DeliveryZoneEditorState extends State<_DeliveryZoneEditor> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _fee;
  late bool _isActive;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.zone?.name ?? '');
    _description = TextEditingController(text: widget.zone?.description ?? '');
    _fee = TextEditingController(text: widget.zone?.fee.toString() ?? '0');
    _isActive = widget.zone?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _fee.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _DeliveryZoneDraft(
        name: _name.text.trim(),
        description:
            _description.text.trim().isEmpty ? null : _description.text.trim(),
        fee: double.parse(_fee.text),
        isActive: _isActive,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.zone == null ? 'Add delivery area' : 'Edit area'),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Area name'),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Enter an area name.'
                      : null,
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: const InputDecoration(
                    labelText: 'Coverage notes (optional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _fee,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Delivery fee (₱)',
                    prefixText: '₱ ',
                  ),
                  validator: (value) {
                    final fee = double.tryParse(value ?? '');
                    return fee == null || fee < 0
                        ? 'Enter a non-negative fee.'
                        : null;
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Available at checkout'),
                  value: _isActive,
                  onChanged: (value) => setState(() => _isActive = value),
                ),
              ],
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

class _LuzonRegionQuickAdd extends StatelessWidget {
  const _LuzonRegionQuickAdd({
    required this.existingZones,
    required this.onAddRegion,
  });

  final List<DeliveryZone> existingZones;
  final Future<void> Function(LuzonDeliveryRegion region) onAddRegion;

  @override
  Widget build(BuildContext context) {
    final existingNames = existingZones
        .map((z) => z.name.trim().toLowerCase())
        .toSet();
    final remaining = kLuzonDeliveryRegions
        .where((r) => !existingNames.contains(r.name.toLowerCase()))
        .toList();
    if (remaining.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick-add Philippine (Luzon) regions:',
          style: AppText.muted.copyWith(fontSize: 12.5),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final region in remaining)
              ActionChip(
                avatar: const Icon(Icons.add_location_alt_outlined, size: 16),
                label: Text(
                  '${region.name} · ₱${region.suggestedFee.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 12),
                ),
                onPressed: () => onAddRegion(region),
              ),
          ],
        ),
      ],
    );
  }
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
              OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      );
}

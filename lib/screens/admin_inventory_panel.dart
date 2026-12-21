import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/ingredient.dart';
import '../services/bakery_service.dart';
import '../services/inventory_service.dart';
import '../theme/theme.dart';

class AdminInventoryPanel extends ConsumerStatefulWidget {
  const AdminInventoryPanel({super.key});

  @override
  ConsumerState<AdminInventoryPanel> createState() =>
      _AdminInventoryPanelState();
}

class _AdminInventoryPanelState extends ConsumerState<AdminInventoryPanel> {
  final _searchController = TextEditingController();
  Stream<List<Ingredient>>? _ingredientsStream;
  String _filter = 'All ingredients';

  @override
  void initState() {
    super.initState();
    _resetStream();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetStream() {
    _ingredientsStream = ref.read(inventoryServiceProvider)?.watchIngredients();
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(inventoryServiceProvider);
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
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.md,
                    children: [
                      SizedBox(
                        width: isCompact ? double.infinity : 280,
                        child: TextField(
                          controller: _searchController,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Search ingredients',
                            prefixIcon: Icon(Icons.search),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 200,
                        child: DropdownButtonFormField<String>(
                          initialValue: _filter,
                          decoration:
                              const InputDecoration(labelText: 'Stock status'),
                          items: const [
                            'All ingredients',
                            'In Stock',
                            'Low Stock',
                            'Out of Stock',
                          ]
                              .map((value) => DropdownMenuItem(
                                  value: value, child: Text(value)))
                              .toList(),
                          onChanged: (value) => setState(
                              () => _filter = value ?? 'All ingredients'),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh inventory',
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: service == null
                            ? null
                            : () => setState(_resetStream),
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed:
                        service == null ? null : () => _editIngredient(service),
                    icon: const Icon(Icons.add),
                    label: const Text('Add ingredient'),
                  ),
                ],
              ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: service == null
                ? const _InventoryMessage(
                    message: 'Connect Supabase to manage ingredient inventory.',
                  )
                : StreamBuilder<List<Ingredient>>(
                    stream: _ingredientsStream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _InventoryMessage(
                          message: friendlyServiceError(snapshot.error!),
                          onRetry: () => setState(_resetStream),
                        );
                      }
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return ListView.separated(
                          itemCount: 4,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (_, __) => Container(
                            height: 76,
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.card),
                              border: Border.all(color: AppColors.line),
                            ),
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 160,
                                  height: 14,
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.line.withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  width: 240,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color:
                                        AppColors.line.withValues(alpha: 0.3),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final ingredients = snapshot.data ?? const <Ingredient>[];
                      final visible = _filterIngredients(ingredients);
                      if (ingredients.isEmpty) {
                        return const _InventoryMessage(
                          message:
                              'No ingredients yet. Add ingredients to start tracking stock.',
                        );
                      }
                      if (visible.isEmpty) {
                        return const _InventoryMessage(
                          message:
                              'No ingredients match your search or filter.',
                        );
                      }
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          final groups = _groupIngredients(visible);
                          final desktop = constraints.maxWidth >= 900;
                          return ListView(
                            children: [
                              for (final group in groups) ...[
                                _IngredientCategoryHeader(group: group),
                                if (desktop)
                                  _IngredientTable(
                                    ingredients: group.ingredients,
                                    onEdit: (item) =>
                                        _editIngredient(service, item),
                                    onDelete: (item) =>
                                        _deleteIngredient(service, item),
                                    onAdjust: (item, amount) =>
                                        _adjustQuantity(service, item, amount),
                                    onHistory: (item) =>
                                        _showHistory(service, item),
                                  )
                                else
                                  _IngredientCards(
                                    ingredients: group.ingredients,
                                    onEdit: (item) =>
                                        _editIngredient(service, item),
                                    onDelete: (item) =>
                                        _deleteIngredient(service, item),
                                    onAdjust: (item, amount) =>
                                        _adjustQuantity(service, item, amount),
                                    onHistory: (item) =>
                                        _showHistory(service, item),
                                  ),
                                const SizedBox(height: AppSpacing.lg),
                              ],
                            ],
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

  List<Ingredient> _filterIngredients(List<Ingredient> ingredients) {
    final query = _searchController.text.trim().toLowerCase();
    return ingredients.where((ingredient) {
      final matchesName = query.isEmpty ||
          ingredient.name.toLowerCase().contains(query) ||
          (ingredient.category?.toLowerCase().contains(query) ?? false);
      final matchesFilter = switch (_filter) {
        'In Stock' => !ingredient.isLowStock && !ingredient.isOutOfStock,
        'Low Stock' => ingredient.isLowStock,
        'Out of Stock' => ingredient.isOutOfStock,
        _ => true,
      };
      return matchesName && matchesFilter;
    }).toList();
  }

  List<_IngredientGroup> _groupIngredients(List<Ingredient> ingredients) {
    final grouped = <String, List<Ingredient>>{};
    for (final ingredient in ingredients) {
      final category = ingredient.category?.trim().isNotEmpty ?? false
          ? ingredient.category!.trim()
          : 'Uncategorized';
      grouped.putIfAbsent(category, () => []).add(ingredient);
    }

    final categories = grouped.keys.toList()
      ..sort((a, b) {
        if (a == 'Uncategorized') return 1;
        if (b == 'Uncategorized') return -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    return [
      for (final category in categories)
        _IngredientGroup(category: category, ingredients: grouped[category]!),
    ];
  }

  Future<void> _editIngredient(
    InventoryService service, [
    Ingredient? ingredient,
  ]) async {
    final bakeryService = ref.read(bakeryServiceProvider);
    final result = await showDialog<({bool saved, int syncedProducts, String category})>(
      context: context,
      builder: (context) => _IngredientEditor(
        service: service,
        bakeryService: bakeryService,
        ingredient: ingredient,
      ),
    );
    if (result?.saved == true && mounted) {
      final base =
          ingredient == null ? 'Ingredient added.' : 'Ingredient saved.';
      final msg = result!.syncedProducts > 0
          ? '$base Auto-added to ${result.syncedProducts} ${result.category} ${result.syncedProducts == 1 ? 'treat' : 'treats'}.'
          : base;
      _showMessage(msg);
    }
  }

  Future<void> _adjustQuantity(
    InventoryService service,
    Ingredient ingredient,
    double amount,
  ) async {
    try {
      await service.adjustQuantity(id: ingredient.id, amount: amount);
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  Future<void> _showHistory(
    InventoryService service,
    Ingredient ingredient,
  ) async {
    try {
      final movements = await service.fetchIngredientMovements(ingredient.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('${ingredient.name} stock history'),
          content: SizedBox(
            width: 460,
            child: movements.isEmpty
                ? const Text('No stock movements have been recorded.')
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: movements.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, index) {
                      final movement = movements[index];
                      final type = switch (movement['movement_type']) {
                        'order_consumption' => 'Used for order',
                        'order_restoration' => 'Restored after cancellation',
                        _ => 'Manual adjustment',
                      };
                      final delta =
                          (movement['quantity_delta'] as num).toDouble();
                      final date =
                          DateTime.parse(movement['created_at'] as String)
                              .toLocal();
                      final unit =
                          movement['unit'] as String? ?? ingredient.unit;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${delta > 0 ? '+' : ''}${_quantity(delta)} $unit · $type',
                        ),
                        subtitle: Text(
                          '${DateFormat('MMM d, yyyy · h:mm a').format(date)}${movement['note'] == null ? '' : '\n${movement['note']}'}',
                        ),
                      );
                    },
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
    } catch (error) {
      if (mounted) _showMessage(friendlyServiceError(error));
    }
  }

  Future<void> _deleteIngredient(
    InventoryService service,
    Ingredient ingredient,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete ingredient?'),
        content: Text('“${ingredient.name}” will be removed from inventory.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await service.deleteIngredient(ingredient.id);
      if (mounted) _showMessage('Ingredient deleted.');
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

class _IngredientCards extends StatelessWidget {
  const _IngredientCards({
    required this.ingredients,
    required this.onEdit,
    required this.onDelete,
    required this.onAdjust,
    required this.onHistory,
  });

  final List<Ingredient> ingredients;
  final ValueChanged<Ingredient> onEdit;
  final ValueChanged<Ingredient> onDelete;
  final void Function(Ingredient, double) onAdjust;
  final ValueChanged<Ingredient> onHistory;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var index = 0; index < ingredients.length; index++) ...[
            if (index > 0) const SizedBox(height: AppSpacing.sm),
            _IngredientCard(
              ingredient: ingredients[index],
              onEdit: () => onEdit(ingredients[index]),
              onDelete: () => onDelete(ingredients[index]),
              onAdjust: (amount) => onAdjust(ingredients[index], amount),
              onHistory: () => onHistory(ingredients[index]),
            ),
          ],
        ],
      );
}

class _IngredientCard extends StatelessWidget {
  const _IngredientCard({
    required this.ingredient,
    required this.onEdit,
    required this.onDelete,
    required this.onAdjust,
    required this.onHistory,
  });

  final Ingredient ingredient;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<double> onAdjust;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ingredient.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  _IngredientStatusBadge(ingredient: ingredient),
                ],
              ),
              if (ingredient.category?.isNotEmpty ?? false)
                Text(ingredient.category!, style: AppText.muted),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'On hand: ${_quantity(ingredient.quantity)} ${ingredient.unit}  ·  Minimum: ${_quantity(ingredient.minimumQuantity)} ${ingredient.unit}',
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Updated ${DateFormat('MMM d, yyyy · h:mm a').format(ingredient.updatedAt.toLocal())}',
                style: AppText.muted,
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Decrease stock by 1 ${ingredient.unit}',
                    onPressed:
                        ingredient.quantity < 1 ? null : () => onAdjust(-1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  IconButton(
                    tooltip: 'Increase stock by 1 ${ingredient.unit}',
                    onPressed: () => onAdjust(1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'View stock history',
                    onPressed: onHistory,
                    icon: const Icon(Icons.history),
                  ),
                  IconButton(
                    tooltip: 'Edit ingredient',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'Delete ingredient',
                    onPressed: onDelete,
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}

class _IngredientGroup {
  const _IngredientGroup({
    required this.category,
    required this.ingredients,
  });

  final String category;
  final List<Ingredient> ingredients;

  int get lowStockCount => ingredients
      .where((ingredient) => ingredient.quantity <= ingredient.minimumQuantity)
      .length;
}

class _IngredientCategoryHeader extends StatelessWidget {
  const _IngredientCategoryHeader({required this.group});

  final _IngredientGroup group;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.md,
          bottom: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                group.category,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              '${group.ingredients.length} ${group.ingredients.length == 1 ? 'ingredient' : 'ingredients'}',
              style: AppText.muted,
            ),
            if (group.lowStockCount > 0) ...[
              const SizedBox(width: AppSpacing.sm),
              _LowStockCountBadge(count: group.lowStockCount),
            ],
          ],
        ),
      );
}

class _LowStockCountBadge extends StatelessWidget {
  const _LowStockCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.legacyTint.withValues(alpha: 0.12),
          borderRadius: AppRadius.pill,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            '$count low',
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: AppColors.legacyTint),
          ),
        ),
      );
}

class _IngredientTable extends StatelessWidget {
  const _IngredientTable({
    required this.ingredients,
    required this.onEdit,
    required this.onDelete,
    required this.onAdjust,
    required this.onHistory,
  });

  final List<Ingredient> ingredients;
  final ValueChanged<Ingredient> onEdit;
  final ValueChanged<Ingredient> onDelete;
  final void Function(Ingredient, double) onAdjust;
  final ValueChanged<Ingredient> onHistory;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                columnSpacing: 20,
                columns: const [
                  DataColumn(label: Text('Ingredient')),
                  DataColumn(label: Text('Category')),
                  DataColumn(label: Text('Current stock')),
                  DataColumn(label: Text('Minimum')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Last updated')),
                  DataColumn(label: Text('Actions')),
                ],
                rows: ingredients.map((ingredient) {
                  return DataRow(
                    cells: [
                      DataCell(Text(
                        ingredient.name,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      )),
                      DataCell(Text(ingredient.category ?? '—')),
                      DataCell(Text(
                        '${_quantity(ingredient.quantity)} ${ingredient.unit}',
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      )),
                      DataCell(Text(
                        '${_quantity(ingredient.minimumQuantity)} ${ingredient.unit}',
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      )),
                      DataCell(_IngredientStatusBadge(ingredient: ingredient)),
                      DataCell(Text(DateFormat('MMM d, yyyy · h:mm a')
                          .format(ingredient.updatedAt.toLocal()))),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip:
                                  'Decrease stock by 1 ${ingredient.unit}',
                              visualDensity: VisualDensity.compact,
                              onPressed: ingredient.quantity < 1
                                  ? null
                                  : () => onAdjust(ingredient, -1),
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 20),
                            ),
                            IconButton(
                              tooltip:
                                  'Increase stock by 1 ${ingredient.unit}',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onAdjust(ingredient, 1),
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 20),
                            ),
                            IconButton(
                              tooltip: 'View stock history',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onHistory(ingredient),
                              icon: const Icon(Icons.history, size: 20),
                            ),
                            IconButton(
                              tooltip: 'Edit ingredient',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onEdit(ingredient),
                              icon: const Icon(Icons.edit_outlined, size: 20),
                            ),
                            IconButton(
                              tooltip: 'Delete ingredient',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => onDelete(ingredient),
                              icon: const Icon(Icons.delete_outline, size: 20),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ),
      );
}

class _IngredientStatusBadge extends StatelessWidget {
  const _IngredientStatusBadge({required this.ingredient});

  final Ingredient ingredient;

  @override
  Widget build(BuildContext context) {
    final status = ingredient.isOutOfStock
        ? 'Out of Stock'
        : ingredient.isLowStock
            ? 'Low Stock'
            : 'In Stock';
    final color = ingredient.isOutOfStock
        ? AppColors.danger
        : ingredient.isLowStock
            ? AppColors.legacyTint
            : AppColors.ok;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.pill,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          status,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
        ),
      ),
    );
  }
}

class _IngredientEditor extends StatefulWidget {
  const _IngredientEditor({
    required this.service,
    this.bakeryService,
    this.ingredient,
  });

  final InventoryService service;
  final BakeryService? bakeryService;
  final Ingredient? ingredient;

  @override
  State<_IngredientEditor> createState() => _IngredientEditorState();
}

class _IngredientEditorState extends State<_IngredientEditor> {
  static const _knownCategories = [
    'Cookies',
    'Red Velvet Selection',
    'Cinnamon Rolls',
    'Muffins',
    'Cookie Box Specials',
    'Cheesecake',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _category;
  late final TextEditingController _quantity;
  late final TextEditingController _unit;
  late final TextEditingController _minimum;
  bool _syncToCategoryProducts = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ingredient = widget.ingredient;
    _name = TextEditingController(text: ingredient?.name ?? '');
    _category = TextEditingController(text: ingredient?.category ?? '');
    _quantity =
        TextEditingController(text: _quantityText(ingredient?.quantity ?? 0));
    _unit = TextEditingController(text: ingredient?.unit ?? 'g');
    _minimum = TextEditingController(
        text: _quantityText(ingredient?.minimumQuantity ?? 0));
  }

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _quantity.dispose();
    _unit.dispose();
    _minimum.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(
            widget.ingredient == null ? 'Add ingredient' : 'Edit ingredient'),
        content: SizedBox(
          width: 460,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter an ingredient name.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _category,
                    onChanged: (_) => setState(() {}),
                    decoration:
                        const InputDecoration(labelText: 'Category (optional)'),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final cat in _knownCategories)
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(cat, style: const TextStyle(fontSize: 12)),
                            selected: _category.text.trim().toLowerCase() ==
                                cat.toLowerCase(),
                            onSelected: (selected) => setState(() {
                              _category.text = selected ? cat : '';
                            }),
                          ),
                      ],
                    ),
                  ),
                  if (_category.text.trim().isNotEmpty &&
                      widget.bakeryService != null) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: _syncToCategoryProducts,
                      onChanged: (v) =>
                          setState(() => _syncToCategoryProducts = v),
                      title: Text(
                        'Auto-add to all ${_category.text.trim()} treats',
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: const Text(
                        'Pastes this ingredient into matching products automatically.',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _quantity,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Current quantity'),
                    validator: (value) => _validateQuantity(value, 'quantity'),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _unit,
                    decoration: const InputDecoration(
                      labelText: 'Unit (g, kg, mL, pcs...)',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a unit.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _minimum,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(labelText: 'Low-stock threshold'),
                    validator: (value) => _validateQuantity(value, 'threshold'),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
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

  String? _validateQuantity(String? value, String label) {
    final quantity = double.tryParse(value?.trim() ?? '');
    return quantity == null || !quantity.isFinite || quantity < 0
        ? 'Enter a valid non-negative $label.'
        : null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await widget.service.saveIngredient(
        id: widget.ingredient?.id,
        name: _name.text,
        category: _category.text,
        quantity: double.parse(_quantity.text.trim()),
        unit: _unit.text,
        minimumQuantity: double.parse(_minimum.text.trim()),
      );
      var synced = 0;
      final cat = _category.text.trim();
      if (_syncToCategoryProducts &&
          cat.isNotEmpty &&
          widget.bakeryService != null) {
        try {
          synced = await widget.bakeryService!.appendIngredientToCategoryProducts(
            category: cat,
            ingredientName: _name.text.trim(),
          );
        } catch (_) {
          // Don't fail ingredient save if product sync hits RLS/network error.
        }
      }
      if (mounted) {
        Navigator.pop(
          context,
          (saved: true, syncedProducts: synced, category: cat),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyServiceError(error))),
        );
        setState(() => _saving = false);
      }
    }
  }
}

class _InventoryMessage extends StatelessWidget {
  const _InventoryMessage({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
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
        ),
      );
}

String _quantity(double value) => NumberFormat('0.###').format(value);

String _quantityText(double value) => value.toString();

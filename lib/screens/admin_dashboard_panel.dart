import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/bakery_service.dart';
import '../theme/theme.dart';

class AdminDashboardPanel extends ConsumerStatefulWidget {
  const AdminDashboardPanel({super.key});

  @override
  ConsumerState<AdminDashboardPanel> createState() =>
      _AdminDashboardPanelState();
}

class _AdminDashboardPanelState extends ConsumerState<AdminDashboardPanel> {
  Map<String, dynamic>? _metrics;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    final service = ref.read(bakeryServiceProvider);
    if (service == null) {
      setState(() {
        _loading = false;
        _error = 'Connect Supabase to load business analytics.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final metrics = await service.fetchAdminMetrics();
      if (mounted) setState(() => _metrics = metrics);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyServiceError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return _DashboardMessage(message: _error!, onRetry: _loadMetrics);
    }

    final metrics = _metrics ?? const <String, dynamic>{};
    final statuses = _records(metrics['status_counts']);
    final trend = _records(metrics['revenue_trend']);
    final stock = _records(metrics['stock_levels']);
    final frequency = _records(metrics['product_frequency']);
    final completed = _countFor(statuses, 'Completed');
    final active = statuses
        .where(
            (row) => !const {'Completed', 'Cancelled'}.contains(row['status']))
        .fold<int>(0, (total, row) => total + _int(row['count']));
    final cancelled = _countFor(statuses, 'Cancelled');
    final revenue = trend.fold<double>(
      0,
      (total, row) => total + _double(row['revenue']),
    );

    return RefreshIndicator(
      onRefresh: _loadMetrics,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = constraints.maxWidth >= 820
              ? (constraints.maxWidth - AppSpacing.lg) / 2
              : constraints.maxWidth;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [
                  _MetricCard(
                    label: 'Completed revenue · 6 months',
                    value: _money(revenue),
                    icon: Icons.payments_outlined,
                  ),
                  _MetricCard(
                    label: 'Average completed order',
                    value: _money(_double(metrics['average_order_value'])),
                    icon: Icons.shopping_bag_outlined,
                  ),
                  _MetricCard(
                    label: 'Active orders',
                    value: '$active',
                    icon: Icons.pending_actions_outlined,
                  ),
                  _MetricCard(
                    label: 'Completed / cancelled',
                    value: '$completed / $cancelled',
                    icon: Icons.task_alt_outlined,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.lg,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: _ChartCard(
                      title: 'Completed revenue trend',
                      child: trend.isEmpty
                          ? const _EmptyChart(
                              message: 'Completed orders will appear here.',
                            )
                          : _RevenueChart(rows: trend),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ChartCard(
                      title: 'Orders by status',
                      child: statuses.isEmpty
                          ? const _EmptyChart(
                              message: 'No orders to chart yet.')
                          : _StatusChart(rows: statuses),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ChartCard(
                      title: 'Stock availability',
                      child: stock.isEmpty
                          ? const _EmptyChart(message: 'No menu items yet.')
                          : _StockChart(rows: stock),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ChartCard(
                      title: 'Most ordered products',
                      child: frequency.isEmpty
                          ? const _EmptyChart(
                              message:
                                  'Product frequency appears after orders.',
                            )
                          : _FrequencyChart(rows: frequency),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: _ChartCard(
                      title: 'Completed order volume',
                      child: trend.isEmpty
                          ? const _EmptyChart(
                              message: 'Completed orders will appear here.',
                            )
                          : _OrderVolumeChart(rows: trend),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Stock levels: low stock is fewer than 5 units. “Untracked” means no count has been entered yet.',
                style: AppText.muted,
                textAlign: TextAlign.center,
              ),
            ],
          );
        },
      ),
    );
  }

  int _countFor(List<Map<String, dynamic>> statuses, String status) {
    for (final row in statuses) {
      if (row['status'] == status) return _int(row['count']);
    }
    return 0;
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                Icon(icon, color: AppColors.accent),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: AppText.muted),
                      const SizedBox(height: AppSpacing.xs),
                      Text(value,
                          style: Theme.of(context).textTheme.titleLarge),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.md),
              SizedBox(height: 270, child: child),
            ],
          ),
        ),
      );
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) => LineChart(
        LineChartData(
          minY: 0,
          minX: 0,
          maxX: rows.length > 1 ? (rows.length - 1).toDouble() : 1,
          gridData: const FlGridData(show: true),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= rows.length) {
                    return const SizedBox.shrink();
                  }
                  final month = DateTime.tryParse(
                    '${rows[index]['month'] as String? ?? ''}-01',
                  );
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      month == null ? '' : DateFormat('MMM yy').format(month),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var index = 0; index < rows.length; index++)
                  FlSpot(index.toDouble(), _double(rows[index]['revenue'])),
              ],
              isCurved: true,
              barWidth: 3,
              color: AppColors.accent,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(
                show: true,
                color: AppColors.accent.withValues(alpha: 0.12),
              ),
            ),
          ],
        ),
      );
}

class _StatusChart extends StatelessWidget {
  const _StatusChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final colors = [
      AppColors.accent,
      AppColors.gold,
      const Color(0xFF6898C9),
      const Color(0xFF66A77D),
      AppColors.danger,
    ];
    final nonZero = rows.where((row) => _int(row['count']) > 0).toList();
    if (nonZero.isEmpty) {
      return const _EmptyChart(message: 'No orders to chart yet.');
    }
    return Row(
      children: [
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 38,
              sections: [
                for (var index = 0; index < nonZero.length; index++)
                  PieChartSectionData(
                    value: _int(nonZero[index]['count']).toDouble(),
                    color: colors[index % colors.length],
                    radius: 54,
                    showTitle: false,
                  ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Wrap(
            direction: Axis.vertical,
            spacing: AppSpacing.sm,
            children: [
              for (var index = 0; index < nonZero.length; index++)
                _LegendItem(
                  color: colors[index % colors.length],
                  text:
                      '${nonZero[index]['status']} · ${_int(nonZero[index]['count'])}',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OrderVolumeChart extends StatelessWidget {
  const _OrderVolumeChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) => BarChart(
        BarChartData(
          minY: 0,
          gridData: const FlGridData(show: true),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 32,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= rows.length) {
                    return const SizedBox.shrink();
                  }
                  final month = DateTime.tryParse(
                    '${rows[index]['month'] as String? ?? ''}-01',
                  );
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      month == null ? '' : DateFormat('MMM yy').format(month),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var index = 0; index < rows.length; index++)
              BarChartGroupData(
                x: index,
                barRods: [
                  BarChartRodData(
                    toY: _int(rows[index]['orders']).toDouble(),
                    color: AppColors.gold,
                    width: 20,
                  ),
                ],
              ),
          ],
        ),
      );
}

class _StockChart extends StatelessWidget {
  const _StockChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final tracked = rows.where((row) => row['quantity'] != null).toList();
    if (tracked.isEmpty) {
      return const _EmptyChart(
        message:
            'Enter stock quantities in the Catalog tab to chart inventory.',
      );
    }
    final low = tracked.where((row) => _int(row['quantity']) < 5).length;
    final available = rows.where((row) => row['available'] == true).length;
    final unavailable = rows.length - available;
    return Column(
      children: [
        Expanded(
          child: BarChart(
            BarChartData(
              minY: 0,
              gridData: const FlGridData(show: true),
              borderData: FlBorderData(show: false),
              titlesData: const FlTitlesData(
                topTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
              ),
              barGroups: [
                BarChartGroupData(
                  x: 0,
                  barRods: [
                    BarChartRodData(
                      toY: available.toDouble(),
                      color: AppColors.accent,
                      width: 28,
                    ),
                  ],
                ),
                BarChartGroupData(
                  x: 1,
                  barRods: [
                    BarChartRodData(
                      toY: unavailable.toDouble(),
                      color: AppColors.danger,
                      width: 28,
                    ),
                  ],
                ),
                BarChartGroupData(
                  x: 2,
                  barRods: [
                    BarChartRodData(
                      toY: low.toDouble(),
                      color: AppColors.gold,
                      width: 28,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Text('Available'),
            Text('Unavailable'),
            Text('Low stock'),
          ],
        ),
      ],
    );
  }
}

class _FrequencyChart extends StatelessWidget {
  const _FrequencyChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Expanded(
            child: BarChart(
              BarChartData(
                minY: 0,
                gridData: const FlGridData(show: true),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(
                  topTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                barGroups: [
                  for (var index = 0; index < rows.length; index++)
                    BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                          toY: _int(rows[index]['quantity']).toDouble(),
                          color: AppColors.accent,
                          width: 16,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 74,
            child: SingleChildScrollView(
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (var index = 0; index < rows.length; index++)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        '${index + 1}. ${rows[index]['product']} · ${_int(rows[index]['quantity'])}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(text, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}

class _EmptyChart extends StatelessWidget {
  const _EmptyChart({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: AppText.muted,
        ),
      );
}

class _DashboardMessage extends StatelessWidget {
  const _DashboardMessage({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center, style: AppText.muted),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(onPressed: onRetry, child: const Text('Refresh')),
            ],
          ),
        ),
      );
}

List<Map<String, dynamic>> _records(dynamic value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .toList();
}

int _int(dynamic value) => (value as num?)?.toInt() ?? 0;

double _double(dynamic value) => (value as num?)?.toDouble() ?? 0;

String _money(double amount) => NumberFormat.currency(
      locale: 'en_PH',
      symbol: '₱',
      decimalDigits: amount % 1 == 0 ? 0 : 2,
    ).format(amount);

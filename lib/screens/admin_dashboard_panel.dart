import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../utils/sales_summary.dart';

class AdminDashboardPanel extends ConsumerStatefulWidget {
  const AdminDashboardPanel({super.key});

  @override
  ConsumerState<AdminDashboardPanel> createState() =>
      _AdminDashboardPanelState();
}

class _AdminDashboardPanelState extends ConsumerState<AdminDashboardPanel> {
  Map<String, dynamic>? _metrics;
  Stream<List<BakeryOrder>>? _ordersStream;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ordersStream = ref.read(bakeryServiceProvider)?.watchOrders();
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
    final metrics = _metrics ?? const <String, dynamic>{};
    final statuses = _records(metrics['status_counts']);
    final trend = _records(metrics['revenue_trend']);
    final stock = _records(metrics['stock_levels']);
    final frequency = _records(metrics['product_frequency']);

    return RefreshIndicator(
      onRefresh: _loadMetrics,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 900;
              final trendCard = _ChartCard(
                title: 'Completed revenue trend',
                child: trend.isEmpty
                    ? const _EmptyChart(
                        message: 'Completed orders will appear here.',
                      )
                    : _RevenueChart(rows: trend),
              );
              final statusCard = _ChartCard(
                title: 'Orders by status',
                child: statuses.isEmpty
                    ? const _EmptyChart(message: 'No orders to chart yet.')
                    : _StatusChart(rows: statuses),
              );
              final stockCard = _ChartCard(
                title: 'Stock availability',
                child: stock.isEmpty
                    ? const _EmptyChart(message: 'No menu items yet.')
                    : _StockChart(rows: stock),
              );
              final frequencyCard = _ChartCard(
                title: 'Most ordered products',
                child: frequency.isEmpty
                    ? const _EmptyChart(
                        message: 'Product frequency appears after orders.',
                      )
                    : _FrequencyChart(rows: frequency),
              );
              final volumeCard = _ChartCard(
                title: 'Completed order volume',
                child: trend.isEmpty
                    ? const _EmptyChart(
                        message: 'Completed orders will appear here.',
                      )
                    : _OrderVolumeChart(rows: trend),
              );

              return ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  _SalesSummarySection(
                    stream: _ordersStream,
                    wide: isWide,
                    onRetry: () => setState(() {
                      _ordersStream =
                          ref.read(bakeryServiceProvider)?.watchOrders();
                    }),
                  ),
                  if (_loading)
                    const SizedBox(
                      height: 180,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (_error != null)
                    _DashboardMessage(message: _error!, onRetry: _loadMetrics),
                  if (!_loading && _error == null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    if (isWide) ...[
                      SizedBox(
                        height: 340,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 2, child: trendCard),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(flex: 1, child: statusCard),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      SizedBox(
                        height: 340,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: stockCard),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(child: frequencyCard),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(child: volumeCard),
                          ],
                        ),
                      ),
                    ] else ...[
                      trendCard,
                      const SizedBox(height: AppSpacing.md),
                      statusCard,
                      const SizedBox(height: AppSpacing.md),
                      stockCard,
                      const SizedBox(height: AppSpacing.md),
                      frequencyCard,
                      const SizedBox(height: AppSpacing.md),
                      volumeCard,
                    ],
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Stock levels: low stock is fewer than 5 units. “Untracked” means no count has been entered yet.',
                      style: AppText.muted,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SalesSummarySection extends StatelessWidget {
  const _SalesSummarySection({
    required this.stream,
    required this.wide,
    required this.onRetry,
  });

  final Stream<List<BakeryOrder>>? stream;
  final bool wide;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (stream == null) {
      return const _DashboardMessage(
        message: 'Connect Supabase to load live sales.',
      );
    }
    return StreamBuilder<List<BakeryOrder>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _DashboardMessage(
            message: friendlyServiceError(snapshot.error!),
            onRetry: onRetry,
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox(
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final totals = summarizeSales(
          snapshot.data ?? const <BakeryOrder>[],
          now: DateTime.now(),
        );
        final cards = [
          _OverviewKpiCardData(
            label: 'Today',
            value: _salesMoney(totals.today.revenue),
            detail: '${totals.today.orderCount} orders',
            icon: Icons.today_outlined,
          ),
          _OverviewKpiCardData(
            label: 'This Week',
            value: _salesMoney(totals.thisWeek.revenue),
            detail: '${totals.thisWeek.orderCount} orders',
            icon: Icons.date_range_outlined,
          ),
          _OverviewKpiCardData(
            label: 'This Month',
            value: _salesMoney(totals.thisMonth.revenue),
            detail: '${totals.thisMonth.orderCount} orders',
            icon: Icons.calendar_month_outlined,
          ),
          _OverviewKpiCardData(
            label: 'Active orders',
            value: '${totals.activeOrderCount}',
            detail: 'Not completed or cancelled',
            icon: Icons.pending_actions_outlined,
          ),
          _OverviewKpiCardData(
            label: 'Pending orders',
            value: '${totals.pendingOrderCount}',
            detail: 'Awaiting confirmation',
            icon: Icons.hourglass_empty_outlined,
          ),
        ];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sales and orders',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(
              builder: (context, constraints) {
                if (wide) {
                  return Row(
                    children: [
                      for (var index = 0; index < cards.length; index++) ...[
                        if (index > 0) const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _OverviewKpiCard(data: cards[index]),
                        ),
                      ],
                    ],
                  );
                }

                final cardWidth = (constraints.maxWidth - AppSpacing.md) / 2;
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final card in cards)
                      SizedBox(
                        width: cardWidth,
                        child: _OverviewKpiCard(data: card),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _OverviewKpiCardData {
  const _OverviewKpiCardData({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
}

class _OverviewKpiCard extends StatelessWidget {
  const _OverviewKpiCard({required this.data});

  final _OverviewKpiCardData data;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 154,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(data.icon, color: AppColors.accent),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        data.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.muted,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      data.value,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  data.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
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
          gridData: const FlGridData(show: true, verticalInterval: 1),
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
                interval: 1,
                reservedSize: 40,
                getTitlesWidget: (value, meta) {
                  if (value != value.roundToDouble()) {
                    return const SizedBox.shrink();
                  }
                  final index = value.round();
                  if (index < 0 || index >= rows.length) {
                    return const SizedBox.shrink();
                  }
                  final month = DateTime.tryParse(
                    '${rows[index]['month'] as String? ?? ''}-01',
                  );
                  return Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.xs,
                      top: AppSpacing.xs,
                      right: AppSpacing.xs,
                    ),
                    child: Text(
                      month == null ? '' : DateFormat('MMM yy').format(month),
                      maxLines: 1,
                      softWrap: false,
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
          gridData: const FlGridData(show: true, verticalInterval: 1),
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
                interval: 1,
                reservedSize: 40,
                getTitlesWidget: (value, meta) {
                  if (value != value.roundToDouble()) {
                    return const SizedBox.shrink();
                  }
                  final index = value.round();
                  if (index < 0 || index >= rows.length) {
                    return const SizedBox.shrink();
                  }
                  final month = DateTime.tryParse(
                    '${rows[index]['month'] as String? ?? ''}-01',
                  );
                  return Padding(
                    padding: const EdgeInsets.only(
                      left: AppSpacing.xs,
                      top: AppSpacing.xs,
                      right: AppSpacing.xs,
                    ),
                    child: Text(
                      month == null ? '' : DateFormat('MMM yy').format(month),
                      maxLines: 1,
                      softWrap: false,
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
  const _DashboardMessage({required this.message, this.onRetry});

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
                OutlinedButton(
                  onPressed: onRetry,
                  child: const Text('Refresh'),
                ),
              ],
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

String _salesMoney(double amount) => NumberFormat.currency(
      locale: 'en_PH',
      symbol: '₱',
      decimalDigits: 2,
    ).format(amount);

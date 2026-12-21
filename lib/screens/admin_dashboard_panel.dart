import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../services/bakery_service.dart';
import '../theme/theme.dart';
import '../utils/sales_summary.dart';
import '../widgets/budget_donut.dart';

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
          constraints: const BoxConstraints(maxWidth: 1320),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxW = constraints.maxWidth;
              final isDesktopWide = maxW >= 1180;
              final isMedium = maxW >= 740 && maxW < 1180;
              final trendCard = _ChartCard(
                title: 'Completed revenue trend',
                child: trend.isEmpty
                    ? const _EmptyChart(
                        message: 'Completed orders will appear here.',
                      )
                    : _RevenueChart(rows: trend),
              );
              final statusCard = _buildStatusDonutCard(statuses);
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
                padding: EdgeInsets.all(maxW < 600 ? AppSpacing.md : AppSpacing.lg),
                children: [
                  _SalesSummarySection(
                    stream: _ordersStream,
                    maxWidth: maxW,
                    onRetry: () => setState(() {
                      _ordersStream =
                          ref.read(bakeryServiceProvider)?.watchOrders();
                    }),
                  ),
                  if (_loading) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _AdminChartsSkeleton(wide: isDesktopWide),
                  ],
                  if (_error != null)
                    _DashboardMessage(message: _error!, onRetry: _loadMetrics),
                  if (!_loading && _error == null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    if (isDesktopWide) ...[
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(flex: 7, child: trendCard),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(flex: 5, child: statusCard),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      IntrinsicHeight(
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
                    ] else if (isMedium) ...[
                      trendCard,
                      const SizedBox(height: AppSpacing.lg),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: statusCard),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(child: volumeCard),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: stockCard),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(child: frequencyCard),
                          ],
                        ),
                      ),
                    ] else ...[
                      trendCard,
                      const SizedBox(height: AppSpacing.md),
                      statusCard,
                      const SizedBox(height: AppSpacing.md),
                      volumeCard,
                      const SizedBox(height: AppSpacing.md),
                      frequencyCard,
                      const SizedBox(height: AppSpacing.md),
                      stockCard,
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

  Widget _buildStatusDonutCard(List<Map<String, dynamic>> statuses) {
    const palette = [
      AppColors.accent, // Rich cocoa
      AppColors.gold, // Warm caramel gold
      Color(0xFF5D84A8), // Muted slate blue
      Color(0xFF538E6B), // Bakery sage green
      AppColors.danger, // Terracotta red
    ];
    final nonZero = statuses.where((row) => _int(row['count']) > 0).toList();
    if (nonZero.isEmpty) {
      return const _ChartCard(
        title: 'Orders by status',
        child: _EmptyChart(message: 'No orders to chart yet.'),
      );
    }
    final slices = [
      for (var i = 0; i < nonZero.length; i++)
        BudgetDonutSlice(
          label: '${nonZero[i]['status'] ?? 'Other'}',
          value: _int(nonZero[i]['count']),
          color: palette[i % palette.length],
        ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: BudgetDonut(
          title: 'Orders by status',
          slices: slices,
          centerSubtitle: 'Total orders',
        ),
      ),
    );
  }
}

class _SalesSummarySection extends StatelessWidget {
  const _SalesSummarySection({
    required this.stream,
    required this.maxWidth,
    required this.onRetry,
  });

  final Stream<List<BakeryOrder>>? stream;
  final double maxWidth;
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
          return _AdminKpiSkeleton(wide: maxWidth >= 1100);
        }
        final totals = summarizeSales(
          snapshot.data ?? const <BakeryOrder>[],
          now: DateTime.now(),
        );
        final cards = [
          _OverviewKpiCardData(
            label: 'Today',
            value: _salesMoney(totals.today.revenue),
            detail:
                '${totals.today.orderCount} ${totals.today.orderCount == 1 ? 'order' : 'orders'}',
            icon: Icons.today_outlined,
          ),
          _OverviewKpiCardData(
            label: 'This Week',
            value: _salesMoney(totals.thisWeek.revenue),
            detail:
                '${totals.thisWeek.orderCount} ${totals.thisWeek.orderCount == 1 ? 'order' : 'orders'}',
            icon: Icons.date_range_outlined,
          ),
          _OverviewKpiCardData(
            label: 'This Month',
            value: _salesMoney(totals.thisMonth.revenue),
            detail:
                '${totals.thisMonth.orderCount} ${totals.thisMonth.orderCount == 1 ? 'order' : 'orders'}',
            icon: Icons.calendar_month_outlined,
          ),
          _OverviewKpiCardData(
            label: 'Active orders',
            value: '${totals.activeOrderCount}',
            detail: 'In kitchen or delivery',
            icon: Icons.pending_actions_outlined,
          ),
          _OverviewKpiCardData(
            label: 'Pending orders',
            value: '${totals.pendingOrderCount}',
            detail: totals.pendingOrderCount > 0
                ? 'Needs confirmation'
                : 'All caught up',
            icon: Icons.hourglass_empty_outlined,
            urgent: totals.pendingOrderCount > 0,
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
                final w = constraints.maxWidth;
                if (w >= 1080) {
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

                if (w >= 640) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.md),
                            Expanded(child: _OverviewKpiCard(data: cards[i])),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(child: _OverviewKpiCard(data: cards[3])),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(child: _OverviewKpiCard(data: cards[4])),
                        ],
                      ),
                    ],
                  );
                }

                final cardWidth = (w - AppSpacing.md) / 2;
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (var i = 0; i < cards.length; i++)
                      SizedBox(
                        width: i == cards.length - 1 ? w : cardWidth,
                        child: _OverviewKpiCard(data: cards[i]),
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
    this.urgent = false,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final bool urgent;
}

class _OverviewKpiCard extends StatelessWidget {
  const _OverviewKpiCard({required this.data});

  final _OverviewKpiCardData data;

  @override
  Widget build(BuildContext context) {
    final urgentBg = data.urgent
        ? AppColors.gold.withValues(alpha: 0.14)
        : AppColors.surface;
    final borderColor = data.urgent
        ? AppColors.gold.withValues(alpha: 0.55)
        : AppColors.line;
    final iconColor = data.urgent ? const Color(0xFF9A5B13) : AppColors.accent;
    return Semantics(
      label: '${data.label}: ${data.value}, ${data.detail}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 136),
        child: Container(
          decoration: BoxDecoration(
            color: urgentBg,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: borderColor),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(data.icon, color: iconColor, size: 17),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      data.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.muted.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (data.urgent)
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFB45309),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    data.value,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: data.urgent
                          ? const Color(0xFF7C3F00)
                          : AppColors.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                data.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: data.urgent
                          ? const Color(0xFF9A5B13)
                          : AppColors.muted,
                      fontWeight:
                          data.urgent ? FontWeight.w600 : FontWeight.w400,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
              SizedBox(height: 250, child: child),
            ],
          ),
        ),
      );
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final maxRevenue = rows.fold<double>(
      0,
      (best, row) => _double(row['revenue']) > best
          ? _double(row['revenue'])
          : best,
    );
    final ceiling = maxRevenue <= 0 ? 100.0 : (maxRevenue * 1.15);
    return LineChart(
      LineChartData(
        minY: 0,
        maxY: ceiling,
        minX: 0,
        maxX: rows.length > 1 ? (rows.length - 1).toDouble() : 1,
        gridData: FlGridData(
          show: true,
          verticalInterval: 1,
          getDrawingHorizontalLine: (_) => FlLine(
            color: AppColors.line.withValues(alpha: 0.7),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
          getDrawingVerticalLine: (_) => FlLine(
            color: AppColors.line.withValues(alpha: 0.5),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            getTooltipItems: (spots) => spots
                .map(
                  (spot) => LineTooltipItem(
                    _salesMoney(spot.y),
                    const TextStyle(
                      color: AppColors.surface,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 54,
              getTitlesWidget: (value, meta) {
                if (value == meta.max && maxRevenue > 0) {
                  return const SizedBox.shrink();
                }
                return Text(
                  _compactPeso(value),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 34,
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
                    month == null ? '' : DateFormat('MMM').format(month),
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
            preventCurveOverShooting: true,
            preventCurveOvershootingThreshold: 0,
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
}

class _OrderVolumeChart extends StatelessWidget {
  const _OrderVolumeChart({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final maxOrders = rows.fold<int>(
      0,
      (best, row) => _int(row['orders']) > best ? _int(row['orders']) : best,
    );
    final interval = _intAxisInterval(maxOrders);
    final ceiling = maxOrders <= 0
        ? 4.0
        : (((maxOrders / interval).ceil() * interval) + interval).toDouble();
    return BarChart(
      BarChartData(
        minY: 0,
        maxY: ceiling,
        gridData: FlGridData(
          show: true,
          horizontalInterval: interval.toDouble(),
          verticalInterval: 1,
          getDrawingHorizontalLine: (_) => FlLine(
            color: AppColors.line.withValues(alpha: 0.7),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
          getDrawingVerticalLine: (_) => const FlLine(
            color: Colors.transparent,
            strokeWidth: 0,
          ),
        ),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.text,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final count = rod.toY.round();
              return BarTooltipItem(
                '$count ${count == 1 ? 'order' : 'orders'}',
                const TextStyle(
                  color: AppColors.surface,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              );
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: interval.toDouble(),
              reservedSize: 32,
              getTitlesWidget: (value, meta) {
                if (value != value.roundToDouble()) {
                  return const SizedBox.shrink();
                }
                return Text(
                  '${value.round()}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 34,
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
                    month == null ? '' : DateFormat('MMM').format(month),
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
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            ),
        ],
      ),
    );
  }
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
    final maxVal = [available, unavailable, low].reduce((a, b) => a > b ? a : b);
    final interval = _intAxisInterval(maxVal);
    return Column(
      children: [
        Expanded(
          child: BarChart(
            BarChartData(
              minY: 0,
              gridData: FlGridData(
                show: true,
                horizontalInterval: interval.toDouble(),
                getDrawingHorizontalLine: (_) => FlLine(
                  color: AppColors.line.withValues(alpha: 0.7),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                ),
                getDrawingVerticalLine: (_) => const FlLine(
                  color: Colors.transparent,
                  strokeWidth: 0,
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: interval.toDouble(),
                    reservedSize: 32,
                    getTitlesWidget: (value, meta) {
                      if (value != value.roundToDouble()) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        '${value.round()}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                      );
                    },
                  ),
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
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(6)),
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
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(6)),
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
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(6)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Text('Available', style: TextStyle(fontSize: 12)),
            Text('Unavailable', style: TextStyle(fontSize: 12)),
            Text('Low stock', style: TextStyle(fontSize: 12)),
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
  Widget build(BuildContext context) {
    final maxQty = rows.fold<int>(
      0,
      (best, row) => _int(row['quantity']) > best ? _int(row['quantity']) : best,
    );
    final interval = _intAxisInterval(maxQty);
    return Column(
      children: [
        Expanded(
          child: BarChart(
            BarChartData(
              minY: 0,
              gridData: FlGridData(
                show: true,
                horizontalInterval: interval.toDouble(),
                getDrawingHorizontalLine: (_) => FlLine(
                  color: AppColors.line.withValues(alpha: 0.7),
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                ),
                getDrawingVerticalLine: (_) => const FlLine(
                  color: Colors.transparent,
                  strokeWidth: 0,
                ),
              ),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => AppColors.text,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final name = rows[group.x]['product'] ?? 'Treat';
                    return BarTooltipItem(
                      '$name\n${rod.toY.round()} ordered',
                      const TextStyle(
                        color: AppColors.surface,
                        fontWeight: FontWeight.w600,
                        fontSize: 11.5,
                      ),
                    );
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: interval.toDouble(),
                    reservedSize: 32,
                    getTitlesWidget: (value, meta) {
                      if (value != value.roundToDouble()) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        '${value.round()}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontFeatures: const [FontFeature.tabularFigures()],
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
                        toY: _int(rows[index]['quantity']).toDouble(),
                        color: AppColors.accent,
                        width: 16,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6)),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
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

String _compactPeso(double value) {
  if (value >= 1000) {
    final k = value / 1000;
    return '₱${k == k.roundToDouble() ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}k';
  }
  return '₱${value.round()}';
}

int _intAxisInterval(int maxVal) {
  if (maxVal <= 5) return 1;
  if (maxVal <= 12) return 2;
  if (maxVal <= 30) return 5;
  return (maxVal / 5).ceil();
}

class _AdminKpiSkeleton extends StatelessWidget {
  const _AdminKpiSkeleton({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final placeholders = List.generate(
      5,
      (_) => Container(
        height: 136,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _SkeletonBar(width: 84, height: 14),
            _SkeletonBar(width: 112, height: 24),
            _SkeletonBar(width: 96, height: 12),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SkeletonBar(width: 160, height: 22),
        const SizedBox(height: AppSpacing.md),
        if (wide)
          Row(
            children: [
              for (var i = 0; i < placeholders.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.md),
                Expanded(child: placeholders[i]),
              ],
            ],
          )
        else
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.md,
            children: [
              for (final box in placeholders)
                SizedBox(width: 160, child: box),
            ],
          ),
      ],
    );
  }
}

class _AdminChartsSkeleton extends StatelessWidget {
  const _AdminChartsSkeleton({required this.wide});

  final bool wide;

  Widget _box(double height) => Container(
        height: height,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SkeletonBar(width: 180, height: 16),
            SizedBox(height: AppSpacing.md),
            Expanded(child: _SkeletonBar(width: double.infinity, height: 180)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!wide) {
      return Column(
        children: [
          _box(280),
          const SizedBox(height: AppSpacing.md),
          _box(260),
        ],
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(flex: 2, child: _box(300)),
            const SizedBox(width: AppSpacing.lg),
            Expanded(flex: 1, child: _box(300)),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: [
            Expanded(child: _box(280)),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: _box(280)),
            const SizedBox(width: AppSpacing.lg),
            Expanded(child: _box(280)),
          ],
        ),
      ],
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.line.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(8),
        ),
      );
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';

/// A single bar entry for [AnimatedBarChart].
class AnimatedBarItem {
  const AnimatedBarItem({
    required this.id,
    required this.label,
    required this.value,
    required this.color,
    this.tooltipLabel,
  });

  final String id;
  final String label;
  final double value;
  final Color color;
  final String? tooltipLabel;
}

/// Interactive animated vertical bar chart inspired by beUI's BarChart.
///
/// Features smooth bar growth on mount/update, dim-on-hover/tap focus, a
/// floating tooltip callout, integer-friendly Y-axis gridlines, and an
/// optional interactive legend — while respecting reduced motion.
class AnimatedBarChart extends StatefulWidget {
  const AnimatedBarChart({
    super.key,
    required this.items,
    required this.formatValue,
    this.showLegend = false,
    this.barWidth = 24,
  });

  final List<AnimatedBarItem> items;
  final String Function(double value) formatValue;
  final bool showLegend;
  final double barWidth;

  @override
  State<AnimatedBarChart> createState() => _AnimatedBarChartState();
}

class _AnimatedBarChartState extends State<AnimatedBarChart> {
  int? _hovered;
  int? _selected;

  int? get _activeIndex => _hovered ?? _selected;

  void _toggleSelect(int index) {
    setState(() => _selected = _selected == index ? null : index);
  }

  static int _axisInterval(double maxVal) {
    final m = maxVal.ceil();
    if (m <= 4) return 1;
    if (m <= 10) return 2;
    if (m <= 25) return 5;
    if (m <= 60) return 10;
    return (m / 4).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final maxRaw = widget.items.fold<double>(
      0,
      (best, item) => item.value > best ? item.value : best,
    );
    final interval = _axisInterval(maxRaw);
    final maxY = maxRaw <= 0
        ? (interval * 2).toDouble()
        : (math.max(interval * 2, (maxRaw / interval).ceil() * interval))
            .toDouble();
    final tickCount = (maxY / interval).round();
    final active = _activeIndex;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Floating tooltip readout strip (fixed height so hovering never shifts layout)
        SizedBox(
          height: 28,
          child: AnimatedSwitcher(
            duration: reduced ? Duration.zero : const Duration(milliseconds: 160),
            child: active != null && active < widget.items.length
                ? Align(
                    key: ValueKey('tip-$active'),
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.text,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: widget.items[active].color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${widget.items[active].tooltipLabel ?? widget.items[active].label} · ${widget.formatValue(widget.items[active].value)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.card,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Align(
                    key: const ValueKey('tip-hint'),
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Hover or tap a bar',
                      style: AppText.muted.copyWith(fontSize: 11),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),

        // Plot area with integer Y-axis ticks, dashed gridlines, and animated bars
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Y-axis labels
              SizedBox(
                width: 28,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var t = tickCount; t >= 0; t--)
                        Text(
                          '${t * interval}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: AppColors.muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Gridlines + Bars + X-axis labels
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          // Horizontal hairline gridlines
                          Positioned.fill(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var t = tickCount; t >= 0; t--)
                                  Container(
                                    height: 1,
                                    color: t == 0
                                        ? AppColors.line
                                        : AppColors.line
                                            .withValues(alpha: 0.45),
                                  ),
                              ],
                            ),
                          ),

                          // Bars
                          Positioned.fill(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < widget.items.length; i++)
                                  Expanded(
                                    child: _AnimatedBarColumn(
                                      item: widget.items[i],
                                      fraction: maxY <= 0
                                          ? 0
                                          : (widget.items[i].value / maxY)
                                              .clamp(0.0, 1.0),
                                      barWidth: widget.barWidth,
                                      dimmed: active != null && active != i,
                                      focused: active == i,
                                      reducedMotion: reduced,
                                      formattedValue: widget
                                          .formatValue(widget.items[i].value),
                                      onHover: (hovering) => setState(() {
                                        _hovered = hovering
                                            ? i
                                            : (_hovered == i ? null : _hovered);
                                      }),
                                      onTap: () => _toggleSelect(i),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    // X-axis category labels
                    SizedBox(
                      height: 18,
                      child: Row(
                        children: [
                          for (var i = 0; i < widget.items.length; i++)
                            Expanded(
                              child: Text(
                                widget.items[i].label,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontSize: 11,
                                      fontWeight: active == i
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: active == i
                                          ? AppColors.text
                                          : AppColors.muted,
                                    ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        if (widget.showLegend) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              for (var i = 0; i < widget.items.length; i++)
                MouseRegion(
                  onEnter: (_) => setState(() => _hovered = i),
                  onExit: (_) => setState(
                    () => _hovered = _hovered == i ? null : _hovered,
                  ),
                  child: InkWell(
                    onTap: () => _toggleSelect(i),
                    borderRadius: BorderRadius.circular(999),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: active == i
                            ? AppColors.text.withValues(alpha: 0.08)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: active != null && active != i
                                  ? widget.items[i].color
                                      .withValues(alpha: 0.35)
                                  : widget.items[i].color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            widget.items[i].label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: active == i
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: active != null && active != i
                                  ? AppColors.muted
                                  : AppColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AnimatedBarColumn extends StatelessWidget {
  const _AnimatedBarColumn({
    required this.item,
    required this.fraction,
    required this.barWidth,
    required this.dimmed,
    required this.focused,
    required this.reducedMotion,
    required this.formattedValue,
    required this.onHover,
    required this.onTap,
  });

  final AnimatedBarItem item;
  final double fraction;
  final double barWidth;
  final bool dimmed;
  final bool focused;
  final bool reducedMotion;
  final String formattedValue;
  final ValueChanged<bool> onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${item.tooltipLabel ?? item.label}: $formattedValue',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => onHover(true),
        onExit: (_) => onHover(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxH = constraints.maxHeight;
              final targetH = item.value <= 0
                  ? 3.0
                  : math.max(6.0, maxH * fraction);
              final effectiveWidth =
                  math.min(barWidth, constraints.maxWidth * 0.62);
              return Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedOpacity(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  opacity: dimmed ? 0.35 : 1.0,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: targetH),
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 420),
                    curve: Curves.easeOutCubic,
                    builder: (context, animatedH, _) => AnimatedContainer(
                      duration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      width: focused ? effectiveWidth + 2 : effectiveWidth,
                      height: animatedH,
                      decoration: BoxDecoration(
                        color: item.value <= 0
                            ? AppColors.line.withValues(alpha: 0.5)
                            : item.color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6),
                        ),
                      ),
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
}

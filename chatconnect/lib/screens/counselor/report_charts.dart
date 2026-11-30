import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';

/// One colour per measure, the same in every chart. Checked for colour
/// blindness and contrast on the card colour.
const reportRequestColor = AppColors.claySkyInk;
const reportAlertColor = AppColors.clayPeachInk;

String _plural(int n, String unit) => '$n $unit${n == 1 ? '' : 's'}';

/// A headline number.
class ReportTile extends StatelessWidget {
  const ReportTile({
    super.key,
    required this.label,
    required this.value,
    this.warn = false,
  });

  final String label;
  final String value;

  /// Adds a warning icon.
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (warn) ...[
                const Icon(
                  PhosphorIconsFill.warningCircle,
                  size: 20,
                  color: AppColors.error,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  value,
                  style: textTheme.headlineSmall?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(label, style: textTheme.labelMedium),
        ],
      ),
    );
  }
}

/// Horizontal bars for one measure, each with its number at the end.
class ReportBars extends StatelessWidget {
  const ReportBars({
    super.key,
    required this.data,
    required this.color,
    required this.unit,
  });

  final Map<String, int> data;
  final Color color;

  /// Singular, e.g. 'request'.
  final String unit;

  @override
  Widget build(BuildContext context) {
    final total = data.values.fold(0, (a, b) => a + b);
    final textTheme = Theme.of(context).textTheme;
    if (total == 0) {
      return Text('Nothing in this period.', style: textTheme.bodyMedium);
    }
    final top = data.values.reduce(math.max);
    return Column(
      children: [
        for (final e in data.entries)
          _HoverBar(
            label: e.key,
            value: e.value,
            fraction: e.value / top,
            color: color,
            tooltip:
                '${_plural(e.value, unit)} · '
                '${(e.value * 100 / total).round()}% of $total\n${e.key}',
          ),
      ],
    );
  }
}

class _HoverBar extends StatefulWidget {
  const _HoverBar({
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
    required this.tooltip,
  });

  final String label;
  final int value;
  final double fraction;
  final Color color;
  final String tooltip;

  @override
  State<_HoverBar> createState() => _HoverBarState();
}

class _HoverBarState extends State<_HoverBar> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final part = (widget.fraction * 1000).round();
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              SizedBox(
                width: 116,
                child: Text(widget.label, style: textTheme.bodyMedium),
              ),
              const SizedBox(width: 8),
              if (part > 0)
                Expanded(
                  flex: part,
                  child: Container(
                    height: 18,
                    decoration: BoxDecoration(
                      color: _hover
                          ? Color.lerp(widget.color, Colors.white, 0.2)
                          : widget.color,
                      borderRadius: const BorderRadius.horizontal(
                        right: Radius.circular(4),
                      ),
                    ),
                  ),
                ),
              // Same width in every row, so the bars stay comparable.
              SizedBox(
                width: 48,
                child: Padding(
                  padding: EdgeInsets.only(left: part > 0 ? 8 : 0),
                  child: Text(
                    '${widget.value}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
              if (part < 1000) Spacer(flex: 1000 - part),
            ],
          ),
        ),
      ),
    );
  }
}

/// Requests and alerts side by side for each month. Both are counts, so
/// they share one axis.
class MonthlyChart extends StatefulWidget {
  const MonthlyChart({super.key, required this.data});

  /// First day of each month → (requests, alerts).
  final Map<DateTime, (int, int)> data;

  @override
  State<MonthlyChart> createState() => _MonthlyChartState();
}

class _MonthlyChartState extends State<MonthlyChart> {
  int _touched = -1;

  /// A round step giving about four gridlines: 1, 2, 5, 10, 20, 50…
  static int _step(int top) {
    var unit = 1;
    while (true) {
      for (final m in const [1, 2, 5]) {
        if (top <= m * unit * 4) return m * unit;
      }
      unit *= 10;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final months = widget.data.keys.toList()..sort();
    final top = widget.data.values.fold(
      0,
      (m, v) => math.max(m, math.max(v.$1, v.$2)),
    );
    if (top == 0) {
      return Text('Nothing in this period.', style: textTheme.bodyMedium);
    }
    final step = _step(top);
    final maxY = ((top / step).ceil() * step).toDouble();
    const axisStyle = TextStyle(fontSize: 11, color: AppColors.inkSoft);

    BarChartRodData rod(int value, Color color, bool lit, double width) =>
        BarChartRodData(
          toY: value.toDouble(),
          width: width,
          color: lit ? Color.lerp(color, Colors.white, 0.2) : color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            _Legend('Appointment requests', reportRequestColor),
            _Legend('Crisis alerts', reportAlertColor),
          ],
        ),
        const SizedBox(height: 16),
        Semantics(
          label: [
            for (final m in months)
              '${DateFormat('MMMM y').format(m)}: '
                  '${_plural(widget.data[m]!.$1, 'request')}, '
                  '${_plural(widget.data[m]!.$2, 'alert')}',
          ].join('. '),
          child: SizedBox(
            height: 230,
            child: LayoutBuilder(
              builder: (context, box) {
                final slot = (box.maxWidth - 36) / months.length;
                final width = (slot * 0.3).clamp(4.0, 24.0);
                return BarChart(
                  BarChartData(
                    maxY: maxY,
                    alignment: BarChartAlignment.spaceAround,
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: step.toDouble(),
                      getDrawingHorizontalLine: (_) => const FlLine(
                        color: AppColors.borderSubtle,
                        strokeWidth: 1,
                      ),
                    ),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 36,
                          interval: step.toDouble(),
                          getTitlesWidget: (v, _) =>
                              Text('${v.round()}', style: axisStyle),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (v, _) {
                            final i = v.round();
                            if (i < 0 || i >= months.length) {
                              return const SizedBox();
                            }
                            // Skips labels that would run into each other.
                            final every = (36 / slot).ceil();
                            if ((months.length - 1 - i) % every != 0) {
                              return const SizedBox();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                DateFormat('MMM').format(months[i]),
                                style: axisStyle,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    barTouchData: BarTouchData(
                      touchExtraThreshold: const EdgeInsets.all(12),
                      touchCallback: (event, response) {
                        final i = event.isInterestedForInteractions
                            ? response?.spot?.touchedBarGroupIndex ?? -1
                            : -1;
                        if (i != _touched) setState(() => _touched = i);
                      },
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => AppColors.ink,
                        fitInsideHorizontally: true,
                        fitInsideVertically: true,
                        getTooltipItem: (group, _, _, _) {
                          final m = months[group.x];
                          final (requests, alerts) = widget.data[m]!;
                          return BarTooltipItem(
                            '${DateFormat('MMMM y').format(m)}\n',
                            const TextStyle(color: Colors.white, fontSize: 12),
                            children: [
                              TextSpan(
                                text:
                                    '${_plural(requests, 'request')}\n'
                                    '${_plural(alerts, 'alert')}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    barGroups: [
                      for (final (i, m) in months.indexed)
                        BarChartGroupData(
                          x: i,
                          barsSpace: 2,
                          barRods: [
                            rod(
                              widget.data[m]!.$1,
                              reportRequestColor,
                              i == _touched,
                              width,
                            ),
                            rod(
                              widget.data[m]!.$2,
                              reportAlertColor,
                              i == _touched,
                              width,
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}

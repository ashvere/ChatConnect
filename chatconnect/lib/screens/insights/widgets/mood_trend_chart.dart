import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../models/insights_models.dart';
import '../../../theme/app_colors.dart';

/// Line chart of the student's mood check-ins. The line takes the colour of
/// each day's most frequent mood and blends between days; days (or months)
/// without a check-in are gaps, not zeros. Tapping a point shows the date
/// and mood, and a colour key sits under the chart.
class MoodTrendChart extends StatelessWidget {
  const MoodTrendChart({super.key, required this.points, this.labelEvery = 1});

  final List<MoodPoint> points;

  /// Show every Nth bottom label (e.g. 7 for a 30-day view).
  final int labelEvery;

  static const _moods = ['Happy', 'Okay', 'Anxious', 'Angry', 'Sad'];

  static Color colorFor(String? mood) => switch (mood) {
    'Happy' => AppColors.clayButterInk,
    'Okay' => AppColors.clayMintInk,
    'Sad' => AppColors.claySkyInk,
    'Angry' => AppColors.clayPeachInk,
    'Anxious' => AppColors.clayLavenderInk,
    _ => AppColors.primaryContainer,
  };

  /// Horizontal gradient with one colour stop per day that has a check-in,
  /// placed at that day's x position, so the line changes colour with mood.
  LinearGradient? _moodGradient({double alpha = 1}) {
    final last = points.length - 1;
    final colors = <Color>[];
    final stops = <double>[];
    for (var i = 0; i < points.length; i++) {
      if (points[i].value == null) continue;
      colors.add(colorFor(points[i].mood).withValues(alpha: alpha));
      stops.add(last == 0 ? 0 : i / last);
    }
    if (colors.length < 2) return null; // one point: plain colour instead
    return LinearGradient(colors: colors, stops: stops);
  }

  @override
  Widget build(BuildContext context) {
    final lineGradient = _moodGradient();
    final fillGradient = _moodGradient(alpha: 0.14);
    final single = points.firstWhere(
      (p) => p.value != null,
      orElse: () => const MoodPoint(label: '', value: null),
    );
    final shown = {for (final p in points) p.mood}.whereType<String>().toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 190,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: 10,
              minX: 0,
              maxX: (points.length - 1).toDouble(),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: 2.5,
                getDrawingHorizontalLine: (value) => const FlLine(
                  color: AppColors.borderSubtle,
                  strokeWidth: 1,
                  dashArray: [4, 4],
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
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    // One label per point: without this fl_chart picks its
                    // own step and labels repeat ("Mon Mon Tue Tue…").
                    interval: 1,
                    reservedSize: 26,
                    getTitlesWidget: (value, meta) {
                      final i = value.round();
                      if ((value - i).abs() > 0.01 ||
                          i < 0 ||
                          i >= points.length) {
                        return const SizedBox();
                      }
                      final last = i == points.length - 1;
                      if (i % labelEvery != 0 && !last) {
                        return const SizedBox();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          points[i].label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: last
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: last ? AppColors.ink : AppColors.outline,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppColors.ink,
                  tooltipBorderRadius: BorderRadius.circular(12),
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${points[s.spotIndex].detail ?? points[s.spotIndex].label}'
                        '\n${points[s.spotIndex].mood ?? ''}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  isCurved: true,
                  preventCurveOverShooting: true,
                  color: lineGradient == null ? colorFor(single.mood) : null,
                  gradient: lineGradient,
                  barWidth: 4,
                  isStrokeCapRound: true,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, bar, index) =>
                        FlDotCirclePainter(
                          radius: 5,
                          color: colorFor(points[index].mood),
                          strokeWidth: 2,
                          strokeColor: Colors.white,
                        ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    color: fillGradient == null
                        ? colorFor(single.mood).withValues(alpha: 0.14)
                        : null,
                    gradient: fillGradient,
                  ),
                  spots: [
                    for (var i = 0; i < points.length; i++)
                      points[i].value == null
                          ? FlSpot.nullSpot
                          : FlSpot(i.toDouble(), points[i].value!),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Colour key; moods that appear in this range are shown bolder.
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final m in _moods)
              Opacity(
                opacity: shown.contains(m) ? 1 : 0.45,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: colorFor(m),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      m,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

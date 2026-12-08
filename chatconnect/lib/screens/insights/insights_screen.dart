import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/insights_models.dart';
import '../../models/mood_entry.dart';
import '../../services/insights_service.dart';
import '../../services/kai_settings.dart';
import '../../services/mood_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/breathing_exercise.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import '../../widgets/gradient_background.dart';
import 'widgets/mood_trend_chart.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int _rangeIndex = 0;
  static const _ranges = ['This Week', 'This Month', 'This Year'];

  /// Buckets check-ins for the selected range: the last 7 days, the last
  /// 30 days, or the last 12 months. Empty buckets stay null (gaps).
  static ({List<MoodPoint> points, int labelEvery, int count}) _trend(
    List<MoodEntry> entries,
    int range,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    MoodPoint bucket(Iterable<MoodEntry> items, String label, String detail) {
      final list = items.toList();
      final counts = <String, int>{};
      for (final e in list) {
        counts[e.moodLabel] = (counts[e.moodLabel] ?? 0) + 1;
      }
      // Most frequent mood; ties go to the most recent (entries are
      // newest first).
      String? top;
      for (final e in list) {
        if (top == null || counts[e.moodLabel]! > counts[top]!) {
          top = e.moodLabel;
        }
      }
      return MoodPoint(
        label: label,
        value: MoodService.averageScore(list),
        mood: top,
        detail: detail,
      );
    }

    if (range == 2) {
      final points = [
        for (var i = 11; i >= 0; i--)
          () {
            final m = DateTime(today.year, today.month - i);
            return bucket(
              entries.where(
                (e) =>
                    e.createdAt.year == m.year && e.createdAt.month == m.month,
              ),
              DateFormat.MMM().format(m),
              DateFormat.yMMMM().format(m),
            );
          }(),
      ];
      final since = DateTime(today.year, today.month - 11);
      return (
        points: points,
        labelEvery: 2,
        count: entries.where((e) => !e.createdAt.isBefore(since)).length,
      );
    }

    final days = range == 1 ? 30 : 7;
    final points = [
      for (var i = days - 1; i >= 0; i--)
        () {
          final d = today.subtract(Duration(days: i));
          return bucket(
            entries.where(
              (e) =>
                  e.createdAt.year == d.year &&
                  e.createdAt.month == d.month &&
                  e.createdAt.day == d.day,
            ),
            range == 1 ? DateFormat.MMMd().format(d) : DateFormat.E().format(d),
            DateFormat('EEE, MMM d').format(d),
          );
        }(),
    ];
    final since = today.subtract(Duration(days: days - 1));
    return (
      points: points,
      labelEvery: range == 1 ? 7 : 1,
      count: entries.where((e) => !e.createdAt.isBefore(since)).length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final insights = context.watch<InsightsService>();
    final kaiInsights = context.watch<KaiSettings?>()?.insightsOn ?? true;
    final summary = insights.weeklySummary;
    final mood = context.watch<MoodService>();
    final trend = _trend(mood.entries, _rangeIndex);

    // "This Week at a Glance": last 7 days vs the 7 before.
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final twoWeeksAgo = now.subtract(const Duration(days: 14));
    final thisWeekAvg = MoodService.averageScore(
      mood.entries.where((e) => e.createdAt.isAfter(weekAgo)),
    );
    final lastWeekAvg = MoodService.averageScore(
      mood.entries.where(
        (e) =>
            e.createdAt.isAfter(twoWeeksAgo) && !e.createdAt.isAfter(weekAgo),
      ),
    );
    final weekDelta = thisWeekAvg != null && lastWeekAvg != null
        ? thisWeekAvg - lastWeekAvg
        : null;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
            children: [
              Text(
                'Your Journey',
                style: textTheme.headlineLarge?.copyWith(fontSize: 28),
              ),
              Text(
                'Track your progress with AI insights',
                style: textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _ranges.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => GlassChip(
                    label: _ranges[i],
                    selected: _rangeIndex == i,
                    onTap: () => setState(() => _rangeIndex = i),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (kaiInsights) ...[
                GlassCard(
                  color: AppColors.clayLavender,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const ClayIconBadge(
                            icon: PhosphorIconsFill.brain,
                            color: AppColors.claySurface,
                            iconColor: AppColors.clayLavenderInk,
                            size: 38,
                          ),
                          const SizedBox(width: 12),
                          Text("Kai's Insight", style: textTheme.headlineSmall),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(insights.kaiInsight, style: textTheme.bodyMedium),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {},
                          icon: const Icon(PhosphorIconsFill.arrowRight),
                          label: const Text('View AI Recommendations'),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const ClayIconBadge(
                              icon: PhosphorIconsFill.trendUp,
                              color: AppColors.claySky,
                              iconColor: AppColors.claySkyInk,
                              size: 38,
                            ),
                            const SizedBox(width: 12),
                            Text('Mood Trend', style: textTheme.headlineSmall),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.clayLavender,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${trend.count} check-in${trend.count == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.clayLavenderInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'From your daily check-ins',
                      style: textTheme.bodyMedium?.copyWith(fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    if (trend.count == 0)
                      _TrendEmpty(range: _ranges[_rangeIndex].toLowerCase())
                    else
                      MoodTrendChart(
                        points: trend.points,
                        labelEvery: trend.labelEvery,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const ClayIconBadge(
                          icon: PhosphorIconsFill.calendarBlank,
                          color: AppColors.clayButter,
                          iconColor: AppColors.clayButterInk,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'This Week at a Glance',
                          style: textTheme.headlineSmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _StatBox(
                            label: 'Average Mood',
                            child: Row(
                              children: [
                                Text(
                                  thisWeekAvg?.toStringAsFixed(1) ?? '–',
                                  style: textTheme.headlineSmall,
                                ),
                                if (thisWeekAvg != null)
                                  const Text(
                                    ' /10',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.outline,
                                    ),
                                  ),
                                if (weekDelta != null &&
                                    weekDelta.abs() >= 0.05) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    weekDelta > 0
                                        ? PhosphorIconsFill.arrowUp
                                        : PhosphorIconsFill.arrowDown,
                                    size: 14,
                                    color: weekDelta > 0
                                        ? AppColors.clayMintInk
                                        : AppColors.claySkyInk,
                                  ),
                                  Text(
                                    weekDelta.abs().toStringAsFixed(1),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: weekDelta > 0
                                          ? AppColors.clayMintInk
                                          : AppColors.claySkyInk,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StatBox(
                            label: 'Total Chats',
                            child: Text(
                              '${summary.totalChats}',
                              style: textTheme.headlineSmall,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Clay(
                      inset: true,
                      depth: 0.6,
                      color: AppColors.clayWell,
                      borderRadius: 18,
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Coping Score',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.outline,
                                ),
                              ),
                              Text(
                                '${summary.copingScorePercent}%',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.clayMintInk,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: summary.copingScorePercent / 100,
                              minHeight: 8,
                              backgroundColor: AppColors.claySurface,
                              color: AppColors.clayMintInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (kaiInsights) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.clayButter,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              PhosphorIconsFill.lightbulb,
                              color: AppColors.clayButterInk,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Kai suggests focusing on sleep quality this weekend.',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const ClayIconBadge(
                          icon: PhosphorIconsFill.chatsCircle,
                          color: AppColors.clayPeach,
                          iconColor: AppColors.clayPeachInk,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Text('Your Words', style: textTheme.headlineSmall),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        for (final w in insights.wordCloud)
                          Text(
                            w.text,
                            style: TextStyle(
                              fontSize: w.weight,
                              fontWeight: w.weight > 20
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: w.weight > 20
                                  ? AppColors.ink
                                  : AppColors.inkSoft,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'PERSONALIZED FOR YOU',
                style: textTheme.labelMedium?.copyWith(letterSpacing: 1.5),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => BreathingExercise.show(context),
                child: const _RecommendationTile(
                  color: AppColors.claySky,
                  iconColor: AppColors.claySkyInk,
                  icon: PhosphorIconsFill.wind,
                  title: 'Breathing Exercise',
                  subtitle: '1-minute guided session',
                ),
              ),
              const SizedBox(height: 24),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const ClayIconBadge(
                          icon: PhosphorIconsFill.trophy,
                          color: AppColors.clayButter,
                          iconColor: AppColors.clayButterInk,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Text('Achievements', style: textTheme.headlineSmall),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 88,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: insights.achievements.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 16),
                        itemBuilder: (context, i) {
                          final a = insights.achievements[i];
                          return Opacity(
                            opacity: a.unlocked ? 1 : 0.5,
                            child: Column(
                              children: [
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    color: AppColors.clayButter,
                                    shape: BoxShape.circle,
                                    boxShadow: clayShadows(0.5),
                                  ),
                                  child: Icon(
                                    a.icon,
                                    color: AppColors.clayButterInk,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: 64,
                                  child: Text(
                                    a.title,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Clay(
      inset: true,
      depth: 0.6,
      color: AppColors.clayWell,
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.outline),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

class _RecommendationTile extends StatelessWidget {
  const _RecommendationTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.iconColor,
  });

  final IconData icon;
  final Color color;
  final Color iconColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          ClayIconBadge(icon: icon, color: color, iconColor: iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.outline,
                  ),
                ),
              ],
            ),
          ),
          ElevatedButton(onPressed: () {}, child: const Text('Try Now')),
        ],
      ),
    );
  }
}

/// Shown instead of the chart when there are no check-ins in the range.
class _TrendEmpty extends StatelessWidget {
  const _TrendEmpty({required this.range});

  final String range;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Clay(
      inset: true,
      depth: 0.5,
      color: AppColors.clayWell,
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Column(
        children: [
          const Text('🌱', style: TextStyle(fontSize: 32)),
          const SizedBox(height: 8),
          Text(
            'No check-ins $range yet',
            style: textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Log how you feel on Home and your mood trend grows here.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => context.go('/dashboard'),
            icon: const Icon(PhosphorIconsFill.smiley, size: 18),
            label: const Text('Check in now'),
          ),
        ],
      ),
    );
  }
}

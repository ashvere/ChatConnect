import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../models/insights_models.dart';
import '../models/journal_entry.dart';
import '../models/mood_entry.dart';

class InsightsService extends ChangeNotifier {
  final List<WordCloudWord> wordCloud = const [
    WordCloudWord(text: 'Grateful', weight: 24),
    WordCloudWord(text: 'Routine', weight: 14),
    WordCloudWord(text: 'Overwhelmed', weight: 28),
    WordCloudWord(text: 'Peaceful', weight: 18),
    WordCloudWord(text: 'Study', weight: 12),
    WordCloudWord(text: 'Pressure', weight: 20),
    WordCloudWord(text: 'Focused', weight: 16),
    WordCloudWord(text: 'Morning', weight: 14),
  ];

  /// Badges earned from the student's own check-ins, journal and goals,
  /// so they always match what the student has actually done.
  static List<Achievement> achievementsFor({
    required List<MoodEntry> moods,
    required List<JournalEntry> journal,
    int goalsDone = 0,
  }) {
    final best = longestStreak(moods.map((e) => e.createdAt));
    final moodDays = {for (final e in moods) _day(e.createdAt)}.length;
    Achievement badge(
      String title,
      String description,
      IconData icon,
      int n,
      int goal,
    ) => Achievement(
      title: title,
      description: description,
      icon: icon,
      progress: n > goal ? goal : n,
      goal: goal,
    );
    return [
      badge(
        'First Check-in',
        'Log how you feel for the first time.',
        PhosphorIconsFill.smiley,
        moods.length,
        1,
      ),
      badge(
        '3 Day Streak',
        'Check in 3 days in a row.',
        PhosphorIconsFill.fire,
        best,
        3,
      ),
      badge(
        '7 Day Streak',
        'Check in 7 days in a row.',
        PhosphorIconsFill.star,
        best,
        7,
      ),
      badge(
        'First Journal',
        'Write your first journal entry.',
        PhosphorIconsFill.notePencil,
        journal.length,
        1,
      ),
      badge(
        'Reflective Writer',
        'Write 5 journal entries.',
        PhosphorIconsFill.bookOpenText,
        journal.length,
        5,
      ),
      badge(
        'Goal Getter',
        'Finish 5 of your goals.',
        PhosphorIconsFill.flagCheckered,
        goalsDone,
        5,
      ),
      badge(
        'First Month',
        'Check in on 30 different days.',
        PhosphorIconsFill.target,
        moodDays,
        30,
      ),
    ];
  }

  /// The longest run of consecutive days with at least one of [times].
  static int longestStreak(Iterable<DateTime> times) {
    final days = {for (final t in times) _day(t)}.toList()..sort();
    var best = 0;
    var run = 0;
    DateTime? prev;
    for (final d in days) {
      // Calendar-day difference, safe across daylight-saving changes.
      final next = prev == null
          ? null
          : DateTime(prev.year, prev.month, prev.day + 1);
      run = (next != null && d == next) ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return best;
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  final String kaiInsight =
      "Based on your conversations, we've noticed you're feeling more "
      'anxious during exam weeks. Here are some tailored coping strategies '
      'to help you navigate this period.';
}

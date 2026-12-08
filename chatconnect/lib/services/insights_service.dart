import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../models/insights_models.dart';
import '../models/journal_entry.dart';
import '../models/mood_entry.dart';
import 'mood_service.dart';

class InsightsService extends ChangeNotifier {
  // ------------------------------------------------------------ your words

  /// Little words left out of "Your Words" (English, Filipino, Hiligaynon).
  static const _stopwords = {
    // English
    'about', 'after', 'again', 'also', 'always', 'and', 'because', 'been',
    'before', 'being', 'but', 'can', 'cant', 'could', 'didnt', 'does',
    'doesnt', 'doing', 'dont', 'down', 'each', 'even', 'every', 'feel',
    'feeling', 'felt', 'from', 'getting', 'going', 'gonna', 'have', 'having',
    'here', 'just', 'know', 'like', 'make', 'maybe', 'more', 'much', 'must',
    'myself', 'need', 'never', 'only', 'other', 'really', 'same', 'should',
    'since', 'some', 'something', 'still', 'such', 'than', 'that', 'thats',
    'their', 'them', 'then', 'there', 'these', 'they', 'thing', 'things',
    'think', 'this', 'those', 'through', 'today', 'very', 'want', 'wanna',
    'was', 'were', 'what', 'when', 'where', 'which', 'while', 'will', 'with',
    'would', 'your', 'youre', 'into', 'over', 'went', 'well', 'yeah',
    'got', 'gets', 'did', 'had', 'has', 'him', 'her', 'his', 'its', 'our',
    'the', 'you', 'are', 'for', 'not', 'all', 'any', 'one', 'out', 'too',
    'way', 'who', 'why', 'how', 'now', 'day', 'lot',
    // Filipino
    'akin', 'ako', 'ang', 'ano', 'araw', 'atin', 'ating', 'ayaw', 'ayoko',
    'bakit', 'bang', 'dahil', 'daw', 'din', 'dito', 'doon', 'gusto', 'hindi',
    'ito', 'iyon', 'kami', 'kanila', 'kasi', 'kay', 'kayo', 'kaya', 'kung',
    'lang', 'lahat', 'mag', 'mga', 'muna', 'naman', 'nang', 'niya', 'nila',
    'nung', 'pala', 'para', 'pero', 'po', 'rin', 'sa', 'sila', 'siya',
    'talaga', 'tapos', 'yung', 'wala', 'sobra', 'parang', 'ngayon', 'pa',
    'kanina', 'lagi', 'kahit', 'pag', 'yun', 'yan', 'iyan', 'natin',
    // Hiligaynon
    'akon', 'amon', 'gid', 'gani', 'indi', 'kag', 'kon', 'man',
    'naga', 'nga', 'diri', 'didto', 'ini', 'ina', 'sang',
    'subong', 'ta', 'tanan', 'pirme', 'bala', 'abi', 'ambot',
  };

  /// The words the student uses most in their mood notes and journal since
  /// [since], biggest first. Worked out on the phone; nothing is sent.
  static List<WordCloudWord> wordsFor({
    required List<MoodEntry> moods,
    required List<JournalEntry> journal,
    required DateTime since,
    int max = 12,
  }) {
    final counts = <String, int>{};
    void addText(String? text) {
      if (text == null) return;
      for (final raw in text.toLowerCase().split(RegExp(r"[^a-zñ']+"))) {
        final w = raw.replaceAll("'", '');
        if (w.length < 4 || _stopwords.contains(w)) continue;
        counts[w] = (counts[w] ?? 0) + 1;
      }
    }

    for (final m in moods) {
      if (m.createdAt.isAfter(since)) addText(m.note);
    }
    for (final j in journal) {
      if (j.createdAt.isAfter(since)) addText('${j.title} ${j.content}');
    }
    final top = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (top.isEmpty) return const [];
    final most = top.first.value;
    final least = top.take(max).last.value;
    return [
      for (final e in top.take(max))
        WordCloudWord(
          text: e.key[0].toUpperCase() + e.key.substring(1),
          // 12 to 28 points, by how often the word comes up.
          weight: most == least
              ? 18
              : 12 + 16 * (e.value - least) / (most - least),
        ),
    ];
  }

  // ---------------------------------------------------------- Kai's insight

  static const _weekdays = [
    'Mondays',
    'Tuesdays',
    'Wednesdays',
    'Thursdays',
    'Fridays',
    'Saturdays',
    'Sundays',
  ];

  /// The mood the student logged most in [entries] (ties go to the most
  /// recent, as entries are newest first), with its count.
  static (String, int)? _topMood(List<MoodEntry> entries) {
    final counts = <String, int>{};
    for (final e in entries) {
      counts[e.moodLabel] = (counts[e.moodLabel] ?? 0) + 1;
    }
    String? top;
    for (final e in entries) {
      if (top == null || counts[e.moodLabel]! > counts[top]!) top = e.moodLabel;
    }
    return top == null ? null : (top, counts[top]!);
  }

  /// "Kai's Insight": a few sentences about the student's own check-ins and
  /// journal (how often, their most common mood, the change from last week,
  /// a harder weekday, a word that keeps coming up). Rule-based and worked
  /// out on the phone; nothing is sent to Kai or anyone else.
  static String insightFor({
    required List<MoodEntry> moods,
    required List<JournalEntry> journal,
    DateTime? now,
  }) {
    if (moods.isEmpty) {
      return "Once you've done a few mood check-ins, I'll point out patterns "
          'here, like which days feel harder and how this week compares '
          'with the last.';
    }
    final today = now ?? DateTime.now();
    final weekAgo = today.subtract(const Duration(days: 7));
    final twoWeeksAgo = today.subtract(const Duration(days: 14));
    final week = moods.where((e) => e.createdAt.isAfter(weekAgo)).toList();
    final lastWeek = moods
        .where(
          (e) =>
              e.createdAt.isAfter(twoWeeksAgo) && !e.createdAt.isAfter(weekAgo),
        )
        .toList();
    final parts = <String>[];

    final top = _topMood(week);
    if (top == null) {
      parts.add(
        "You haven't checked in this week yet. Last time, you were feeling "
        '${moods.first.moodLabel.toLowerCase()}.',
      );
    } else {
      final n = week.length;
      parts.add(
        "You've checked in $n ${n == 1 ? 'time' : 'times'} this week"
        '${n == 1 ? ' and felt ${top.$1.toLowerCase()}.' : ', and felt ${top.$1.toLowerCase()} most often (${top.$2} of $n).'}',
      );
    }

    final thisAvg = MoodService.averageScore(week);
    final lastAvg = MoodService.averageScore(lastWeek);
    if (thisAvg != null && lastAvg != null) {
      final d = thisAvg - lastAvg;
      if (d >= 0.5) {
        parts.add(
          'Your mood is up ${d.toStringAsFixed(1)} points from last week. '
          "Whatever you've been doing, keep it up.",
        );
      } else if (d <= -0.5) {
        parts.add(
          'Your mood is ${(-d).toStringAsFixed(1)} points lower than last '
          'week. Be gentle with yourself, and remember the Guidance Office '
          'is here if you want to talk.',
        );
      }
    }

    // A weekday that's clearly harder, from the last 8 weeks.
    final since = today.subtract(const Duration(days: 56));
    final recent = moods.where((e) => e.createdAt.isAfter(since)).toList();
    final byDay = <int, List<MoodEntry>>{};
    for (final e in recent) {
      byDay.putIfAbsent(e.createdAt.weekday, () => []).add(e);
    }
    final days = byDay.entries.where((d) => d.value.length >= 2).toList();
    final overall = MoodService.averageScore(recent);
    if (days.length >= 3 && overall != null) {
      days.sort(
        (a, b) => MoodService.averageScore(
          a.value,
        )!.compareTo(MoodService.averageScore(b.value)!),
      );
      final low = days.first;
      if (overall - MoodService.averageScore(low.value)! >= 1.5) {
        parts.add(
          'Your check-ins tend to be lower on ${_weekdays[low.key - 1]}, so '
          'plan something kind for yourself then.',
        );
      }
    }

    final words = wordsFor(
      moods: moods,
      journal: journal,
      since: today.subtract(const Duration(days: 30)),
      max: 1,
    );
    if (words.isNotEmpty && parts.length < 3) {
      parts.add(
        '"${words.first.text}" comes up a lot in your notes and journal '
        'lately.',
      );
    }
    return parts.join(' ');
  }

  /// One suggestion that fits the mood the student logged most this week.
  static String tipFor(List<MoodEntry> moods, {DateTime? now}) {
    final weekAgo = (now ?? DateTime.now()).subtract(const Duration(days: 7));
    final top = _topMood(
      moods.where((e) => e.createdAt.isAfter(weekAgo)).toList(),
    );
    return switch (top?.$1) {
      'Anxious' =>
        'Kai suggests a 1-minute breathing break when worry starts to build.',
      'Sad' =>
        'Kai suggests reaching out to someone you trust, or writing in your '
            'journal tonight.',
      'Angry' =>
        'Kai suggests a short walk before you respond when you feel heated.',
      'Okay' =>
        'Kai suggests one small thing that usually lifts your mood, like '
            'music or a walk.',
      'Happy' =>
        'Kai suggests writing down what went well, so you can look back on '
            'it on harder days.',
      _ => 'Kai suggests a quick check-in today so your insights can start.',
    };
  }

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
}

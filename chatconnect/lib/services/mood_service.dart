import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/mood_entry.dart';
import 'auth_service.dart';

/// The student's mood check-ins (dashboard emoji row, check-in sheet, home
/// screen widget).
///
/// With Supabase configured they're saved to the private `mood_entries`
/// table (see supabase/migrations/20261126000000_mood_entries.sql) and
/// loaded back on sign-in, so the Insights trend, the streak and the mood
/// score reflect every check-in. Offline (demo mode), or if that migration
/// hasn't been run yet, they're kept in memory for the session only.
class MoodService extends ChangeNotifier {
  MoodService({SupabaseClient? client, AuthService? auth})
    : _client = client,
      _auth = auth {
    _auth?.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final SupabaseClient? _client;
  final AuthService? _auth;
  String? _loadedForUserId;

  /// Newest first.
  final List<MoodEntry> _entries = [];

  /// How far back the trend can look ("This Year").
  static const _history = Duration(days: 366);

  /// 0–10 score per mood, used for the trend line and the mood score.
  static const scores = <String, double>{
    'Happy': 9,
    'Okay': 6.5,
    'Anxious': 4,
    'Angry': 3.5,
    'Sad': 3,
  };

  static const emojis = <String, String>{
    'Happy': '😊',
    'Okay': '😐',
    'Sad': '😔',
    'Angry': '😡',
    'Anxious': '😰',
  };

  List<MoodEntry> get entries => List.unmodifiable(_entries);

  /// Consecutive days, ending today (or yesterday, so the streak doesn't
  /// look broken before today's check-in), with at least one check-in.
  int get streakDays {
    final days = {for (final e in _entries) _dayOf(e.createdAt)};
    var day = _dayOf(DateTime.now());
    if (!days.contains(day)) day = day.subtract(const Duration(days: 1));
    var streak = 0;
    while (days.contains(day)) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Check-ins from the last 7 days, newest first.
  List<MoodEntry> get thisWeek {
    final since = DateTime.now().subtract(const Duration(days: 7));
    return _entries.where((e) => e.createdAt.isAfter(since)).toList();
  }

  /// Average check-in score over the last 7 days, as a percentage (the
  /// Insights tab's "Average Mood" × 10, so both always agree). Null when
  /// there are no check-ins in that window.
  int? get moodScorePercent {
    final avg = averageScore(thisWeek);
    return avg == null ? null : (avg * 10).round();
  }

  /// Mean 0–10 score of [entries], or null if empty.
  static double? averageScore(Iterable<MoodEntry> entries) {
    var sum = 0.0;
    var n = 0;
    for (final e in entries) {
      final s = scores[e.moodLabel];
      if (s == null) continue;
      sum += s;
      n++;
    }
    return n == 0 ? null : sum / n;
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  Future<void> _onAuthChanged() async {
    final user = _auth?.currentUser;
    final userId = (user == null || user.isCounselor) ? null : user.id;
    if (userId == _loadedForUserId) return;
    _loadedForUserId = userId;
    _entries.clear();
    notifyListeners();

    final client = _client;
    if (client == null || userId == null) return;
    try {
      final since = DateTime.now().subtract(_history).toUtc();
      final rows = await client
          .from('mood_entries')
          .select()
          .eq('student_id', userId)
          .gte('created_at', since.toIso8601String())
          .order('created_at', ascending: false)
          .limit(2000);
      if (_loadedForUserId != userId) return; // signed out meanwhile
      _entries
        ..clear()
        ..addAll(rows.map(_fromRow));
      notifyListeners();
    } catch (e) {
      // Table missing (migration not run) or offline: keep session-only.
      debugPrint('Could not load mood check-ins: $e');
    }
  }

  static MoodEntry _fromRow(Map<String, dynamic> row) => MoodEntry(
    id: row['id'] as String,
    userId: row['student_id'] as String,
    moodEmoji: row['mood_emoji'] as String,
    moodLabel: row['mood_label'] as String,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    note: row['note'] as String?,
  );

  /// A quick emoji tap this recent is replaced by the next check-in
  /// instead of counted again, so changing your mind, or tapping an emoji
  /// and then filling in the check-in sheet, stays one check-in.
  static const replaceWindow = Duration(minutes: 10);

  /// Saves in order, so a replaced check-in is in the database before it's
  /// deleted.
  Future<void> _saving = Future.value();

  void logMood(String emoji, String label, {String? note}) {
    final now = DateTime.now();
    final entry = MoodEntry(
      id: 'mood-${now.microsecondsSinceEpoch}',
      userId: _auth?.currentUser?.id ?? 'local',
      moodEmoji: emoji,
      moodLabel: label,
      createdAt: now,
      note: note,
    );
    final last = _entries.isEmpty ? null : _entries.first;
    final replaces =
        last != null &&
        last.note == null &&
        now.difference(last.createdAt) < replaceWindow;
    // Shown right away; the save happens in the background.
    if (replaces) _entries.removeAt(0);
    _entries.insert(0, entry);
    notifyListeners();
    _saving = _saving.then((_) async {
      if (replaces) await _delete(last);
      await _save(entry);
    });
  }

  Future<void> _delete(MoodEntry entry) async {
    final client = _client;
    if (client == null || _loadedForUserId == null) return;
    try {
      await client
          .from('mood_entries')
          .delete()
          .eq('student_id', _loadedForUserId!)
          .eq('created_at', entry.createdAt.toUtc().toIso8601String());
    } catch (e) {
      debugPrint('Could not replace mood check-in: $e');
    }
  }

  Future<void> _save(MoodEntry entry) async {
    final client = _client;
    if (client == null || _loadedForUserId == null) return;
    try {
      await client.from('mood_entries').insert({
        'student_id': _loadedForUserId,
        'mood_label': entry.moodLabel,
        'mood_emoji': entry.moodEmoji,
        'note': entry.note,
        'created_at': entry.createdAt.toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Could not save mood check-in: $e');
    }
  }

  @override
  void dispose() {
    _auth?.removeListener(_onAuthChanged);
    super.dispose();
  }
}

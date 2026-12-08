import 'package:chatconnect/models/journal_entry.dart';
import 'package:chatconnect/models/mood_entry.dart';
import 'package:chatconnect/services/insights_service.dart';
import 'package:chatconnect/services/mood_service.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 8, 20); // a Tuesday evening

MoodEntry _mood(String label, int daysAgo, {String? note}) => MoodEntry(
  id: '$label-$daysAgo',
  userId: 'u',
  moodEmoji: '',
  moodLabel: label,
  createdAt: _now.subtract(Duration(days: daysAgo)),
  note: note,
);

JournalEntry _journal(String content, int daysAgo) => JournalEntry(
  id: 'j-$daysAgo',
  userId: 'u',
  title: 'Entry',
  content: content,
  createdAt: _now.subtract(Duration(days: daysAgo)),
);

void main() {
  moodReplaceTests();

  test('no check-ins: explains what will appear', () {
    final text = InsightsService.insightFor(
      moods: const [],
      journal: const [],
      now: _now,
    );
    expect(text, contains('Once you'));
  });

  test('insight uses the real check-ins and the change from last week', () {
    final moods = [
      _mood('Anxious', 0),
      _mood('Anxious', 1),
      _mood('Okay', 2),
      _mood('Happy', 8),
      _mood('Happy', 9),
    ];
    final text = InsightsService.insightFor(
      moods: moods,
      journal: const [],
      now: _now,
    );
    expect(text, contains('3 times this week'));
    expect(text, contains('anxious most often (2 of 3)'));
    expect(text, contains('lower than last week'));
    expect(InsightsService.tipFor(moods, now: _now), contains('breathing'));
  });

  test('your words come from notes and journal, without filler words', () {
    final words = InsightsService.wordsFor(
      moods: [_mood('Sad', 1, note: 'exams again, so tired of exams')],
      journal: [
        _journal('The exams are hard and I am tired. Kapoy gid.', 2),
        _journal('Old entry about thesis', 400),
      ],
      since: _now.subtract(const Duration(days: 30)),
    );
    final texts = words.map((w) => w.text).toList();
    expect(texts.first, 'Exams');
    expect(texts, contains('Tired'));
    expect(texts, contains('Kapoy'));
    expect(texts, isNot(contains('Thesis'))); // outside the range
    expect(texts, isNot(contains('Again')));
    expect(texts, isNot(contains('Gid')));
  });
}

void moodReplaceTests() {
  test('changing your mind right away stays one check-in', () {
    final mood = MoodService();
    mood.logMood('😊', 'Happy');
    mood.logMood('😐', 'Okay');
    mood.logMood('😐', 'Okay', note: 'tired after class');
    expect(mood.entries, hasLength(1));
    expect(mood.entries.first.moodLabel, 'Okay');
    expect(mood.entries.first.note, 'tired after class');

    // A check-in with a note is kept; the next one is new.
    mood.logMood('😔', 'Sad');
    expect(mood.entries, hasLength(2));
  });
}

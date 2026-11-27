import 'package:flutter/material.dart';

/// One point on the mood trend: a day (or month) of check-ins.
class MoodPoint {
  const MoodPoint({
    required this.label,
    required this.value,
    this.mood,
    this.detail,
  });

  /// Short axis label, e.g. "Mon" or "Nov".
  final String label;

  /// Average 0–10 score, or null if there were no check-ins.
  final double? value;

  /// Most frequent mood in this bucket (Happy/Okay/Sad/Angry/Anxious).
  final String? mood;

  /// Longer label for the tooltip, e.g. "Mon, Nov 23".
  final String? detail;
}

class WordCloudWord {
  const WordCloudWord({required this.text, required this.weight});

  final String text;
  final double weight;
}

class Achievement {
  const Achievement({
    required this.title,
    required this.icon,
    required this.unlocked,
  });

  final String title;
  final IconData icon;
  final bool unlocked;
}

class WeeklySummary {
  const WeeklySummary({
    required this.averageMood,
    required this.moodDelta,
    required this.totalChats,
    required this.aiChats,
    required this.counselorChats,
    required this.copingScorePercent,
  });

  final double averageMood;
  final double moodDelta;
  final int totalChats;
  final int aiChats;
  final int counselorChats;
  final int copingScorePercent;
}

class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.userId,
    required this.title,
    required this.content,
    required this.createdAt,
    this.moodEmoji,
  });

  final String id;
  final String userId;
  final String title;
  final String content;
  final DateTime createdAt;
  final String? moodEmoji;

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'title': title,
    'content': content,
    'created_at': createdAt.toUtc().toIso8601String(),
    'mood_emoji': moodEmoji,
  };

  factory JournalEntry.fromJson(Map<String, dynamic> j) => JournalEntry(
    id: j['id'] as String,
    userId: j['user_id'] as String,
    title: j['title'] as String,
    content: j['content'] as String,
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    moodEmoji: j['mood_emoji'] as String?,
  );
}

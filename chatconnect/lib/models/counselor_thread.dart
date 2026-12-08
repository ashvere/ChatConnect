/// One student's chat thread with the Guidance Office.
class CounselorThread {
  const CounselorThread({
    required this.id,
    required this.studentId,
    required this.lastMessageAt,
    this.lastMessagePreview,
    this.lastSenderId,
    this.studentReadAt,
    this.counselorReadAt,
  });

  final String id;
  final String studentId;
  final DateTime lastMessageAt;
  final String? lastMessagePreview;
  final String? lastSenderId;

  /// When each side last opened the chat (for "Seen").
  final DateTime? studentReadAt;
  final DateTime? counselorReadAt;

  /// True when the student sent the latest message (a counselor owes a reply).
  bool get awaitingCounselor =>
      lastSenderId != null && lastSenderId == studentId;

  /// The student wrote since a counselor last had the chat open.
  bool get unread =>
      awaitingCounselor &&
      (counselorReadAt == null || counselorReadAt!.isBefore(lastMessageAt));

  factory CounselorThread.fromRow(Map<String, dynamic> row) {
    return CounselorThread(
      id: row['id'] as String,
      studentId: row['student_id'] as String,
      lastMessageAt: DateTime.parse(row['last_message_at'] as String).toLocal(),
      lastMessagePreview: row['last_message_preview'] as String?,
      lastSenderId: row['last_sender_id'] as String?,
      studentReadAt: _date(row['student_read_at']),
      counselorReadAt: _date(row['counselor_read_at']),
    );
  }
}

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

class ThreadMessage {
  const ThreadMessage({
    required this.id,
    required this.threadId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.isAuto = false,
  });

  final String id;
  final String threadId;
  final String senderId;
  final String body;
  final DateTime createdAt;

  /// The Guidance Office's automatic out-of-office reply.
  final bool isAuto;

  factory ThreadMessage.fromRow(Map<String, dynamic> row) {
    return ThreadMessage(
      id: row['id'] as String,
      threadId: row['thread_id'] as String,
      senderId: row['sender_id'] as String,
      body: row['body'] as String,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      isAuto: row['is_auto'] as bool? ?? false,
    );
  }
}

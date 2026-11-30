/// A private note a counselor writes about a student. Only counselors can
/// read these (see supabase/migrations/20261128000000_counselor_tools.sql);
/// the student app never loads them.
class SessionNote {
  const SessionNote({
    required this.id,
    required this.studentId,
    required this.authorId,
    required this.body,
    required this.createdAt,
    required this.updatedAt,
    this.appointmentId,
  });

  final String id;
  final String studentId;

  /// The appointment this note is about, if any.
  final String? appointmentId;
  final String authorId;
  final String body;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get wasEdited => updatedAt.difference(createdAt).inSeconds > 5;

  factory SessionNote.fromRow(Map<String, dynamic> row) {
    return SessionNote(
      id: row['id'] as String,
      studentId: row['student_id'] as String,
      appointmentId: row['appointment_id'] as String?,
      authorId: row['author_id'] as String,
      body: row['body'] as String,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
    );
  }

  SessionNote copyWith({String? body, DateTime? updatedAt}) => SessionNote(
    id: id,
    studentId: studentId,
    appointmentId: appointmentId,
    authorId: authorId,
    body: body ?? this.body,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/session_note.dart';

/// Private counselor notes about a student. Counselor app only.
///
/// Two implementations: [SupabaseSessionNotesRepository] (real, live) and
/// DemoSessionNotesRepository (offline, see services/demo/).
abstract class SessionNotesRepository {
  String? get currentUserId;

  /// Notes about [studentId], newest first, updating live.
  Stream<List<SessionNote>> watch(String studentId);

  Future<void> add({
    required String studentId,
    required String body,
    String? appointmentId,
  });

  /// Only the author can edit or delete (enforced by the database too).
  Future<void> update(String noteId, String body);
  Future<void> delete(String noteId);
}

class SupabaseSessionNotesRepository implements SessionNotesRepository {
  SupabaseSessionNotesRepository(this._client);

  final SupabaseClient _client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Stream<List<SessionNote>> watch(String studentId) => _client
      .from('session_notes')
      .stream(primaryKey: ['id'])
      .eq('student_id', studentId)
      .order('created_at')
      .map(
        (rows) =>
            rows.map(SessionNote.fromRow).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  @override
  Future<void> add({
    required String studentId,
    required String body,
    String? appointmentId,
  }) async {
    final me = currentUserId;
    if (me == null) throw Exception('Please sign in again.');
    await _client.from('session_notes').insert({
      'student_id': studentId,
      'author_id': me,
      'body': body.trim(),
      'appointment_id': ?appointmentId,
    });
  }

  @override
  Future<void> update(String noteId, String body) async {
    await _client
        .from('session_notes')
        .update({'body': body.trim()})
        .eq('id', noteId);
  }

  @override
  Future<void> delete(String noteId) async {
    await _client.from('session_notes').delete().eq('id', noteId);
  }
}

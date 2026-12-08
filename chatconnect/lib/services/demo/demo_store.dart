import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../models/appointment.dart';
import '../../models/counselor_thread.dart';
import '../../models/crisis_alert.dart';
import '../../models/office.dart';
import '../../models/session_note.dart';
import '../../models/user_profile.dart';
import '../auth_service.dart';
import '../counselor_chat_repository.dart';
import '../counselor_service.dart';
import '../crisis_alert_reporter.dart';
import '../session_notes_repository.dart';
import '../table_store.dart';

/// Offline demo data for the counselor side, kept in memory while the app
/// runs (used when Supabase isn't configured). Lets you show the full flow
/// on one device: log in as a student, book / trigger an alert, log out,
/// log in as `counselor@demo`, and handle it.
///
/// All sample students and messages are fictional.
class DemoStore extends ChangeNotifier {
  DemoStore() {
    _seed();
  }

  static const counselorId = 'demo-counselor';

  final profiles = <String, UserProfile>{};
  final alerts = <CrisisAlert>[];
  final appointments = <Appointment>[];
  final threads = <CounselorThread>[];
  final notes = <SessionNote>[];

  /// Tables behind OfficeService and StudentSupportService.
  late final tables = MemoryTableStore(onRpc: _rpc);
  final _messages = <String, List<ThreadMessage>>{};

  final _changes = StreamController<void>.broadcast();
  int _nextId = 1;

  String _id(String prefix) => '$prefix-${_nextId++}';

  UserProfile get counselor => profiles[counselorId]!;

  /// Stand-ins for the database functions.
  Future<dynamic> _rpc(String name, Row params) async {
    final me = tables.uid;
    switch (name) {
      case 'close_my_handoff':
        for (final r in tables.rows('handoff_requests').toList()) {
          if (r['student_id'] == me && r['status'] != 'closed') {
            await tables.update(
              'handoff_requests',
              {'id': r['id']},
              {'status': 'closed'},
            );
          }
        }
      case 'peer_escalate':
        final t = (await tables.select(
          'peer_threads',
          match: {'id': params['p_thread'] as String},
        )).first;
        addAlert(
          t['student_id'] as String,
          CrisisSource.peer,
          params['p_note'] as String,
        );
      case 'request_account_deletion':
        final asked = tables
            .rows('account_deletion_requests')
            .any((r) => r['student_id'] == me);
        if (me != null && !asked) {
          tables.add('account_deletion_requests', {
            'student_id': me,
            'requested_at': DateTime.now().toUtc().toIso8601String(),
          });
        }
      case 'cancel_account_deletion':
        if (me != null) {
          await tables.delete('account_deletion_requests', {'student_id': me});
        }
      case 'available_slots':
        return _availableSlots(DateTime.parse(params['p_day'] as String));
    }
    return null;
  }

  Map<String, dynamic> _availableSlots(DateTime day) {
    final hours = tables.rows('counselor_hours').map(WorkHours.fromRow);
    final blocks = tables.rows('counselor_blocks').map(BlockedTime.fromRow);
    final slots = <DateTime>{};
    for (final h in hours.where((h) => h.weekday == day.weekday)) {
      for (var m = h.startMin; m + 45 <= h.endMin; m += 45) {
        final s = DateTime(day.year, day.month, day.day, 0, m);
        final end = s.add(Appointment.sessionLength);
        final busy =
            blocks.any(
              (b) =>
                  b.counselorId == h.counselorId &&
                  b.start.isBefore(end) &&
                  b.end.isAfter(s),
            ) ||
            appointments.any(
              (a) =>
                  a.handledBy == h.counselorId &&
                  a.status == AppointmentStatus.confirmed &&
                  a.preferredDate.isBefore(end) &&
                  a.preferredDate.add(Appointment.sessionLength).isAfter(s),
            );
        if (!busy && s.isAfter(DateTime.now())) slots.add(s);
      }
    }
    return {
      'configured': hours.isNotEmpty,
      'slots': [for (final s in slots.toList()..sort()) s.toIso8601String()],
    };
  }

  /// Keeps the report tables in step with the lists.
  void _mirror(CrisisAlert a) => tables.upsert('crisis_alerts', {
    'id': a.id,
    'handled_by': a.handledBy,
    'student_id': a.studentId,
    'source': a.source.name,
    'status': a.status.dbValue,
    'created_at': a.createdAt.toIso8601String(),
  }, onConflict: 'id');

  void _mirrorAppointment(Appointment a) => tables.upsert('appointments', {
    'id': a.id,
    'student_id': a.userId,
    'type': a.type.name,
    'subject': a.subject,
    'status': a.status.name,
    'outcome': a.outcome?.dbValue,
    'preferred_at': a.preferredDate.toIso8601String(),
    'created_at': a.createdAt.toIso8601String(),
  }, onConflict: 'id');

  void _changed() {
    notifyListeners();
    _changes.add(null);
  }

  void upsertProfile(UserProfile p) {
    profiles[p.id] = p;
    _changed();
  }

  // ------------------------------------------------------------- alerts
  void addAlert(String studentId, CrisisSource source, String excerpt) {
    alerts.insert(
      0,
      CrisisAlert(
        id: _id('alert'),
        studentId: studentId,
        source: source,
        status: CrisisAlertStatus.newAlert,
        createdAt: DateTime.now(),
        excerpt: excerpt,
      ),
    );
    _mirror(alerts.first);
    _changed();
  }

  bool claimAlert(String id, String me, {bool takeOver = false}) {
    final a = alerts.firstWhere((a) => a.id == id);
    if (a.handledBy != null && !takeOver) return false;
    updateAlert(
      id,
      a.status == CrisisAlertStatus.newAlert
          ? CrisisAlertStatus.acknowledged
          : a.status,
      null,
      me: me,
      takeOver: true,
    );
    return true;
  }

  void updateAlert(
    String id,
    CrisisAlertStatus status,
    String? note, {
    String? me,
    bool takeOver = false,
    ContactMethod? contact,
    String? resolutionNote,
  }) {
    final i = alerts.indexWhere((a) => a.id == id);
    if (i == -1) return;
    final a = alerts[i];
    final logged = resolutionNote ?? note;
    tables.add('crisis_alert_events', {
      'alert_id': id,
      'actor_id': me,
      'status': status.dbValue,
      if (logged != null && logged.trim().isNotEmpty) 'note': logged.trim(),
      if (contact != null) 'contact_method': contact.dbValue,
    });
    alerts[i] = CrisisAlert(
      id: a.id,
      studentId: a.studentId,
      source: a.source,
      status: status,
      createdAt: a.createdAt,
      excerpt: a.excerpt,
      counselorNote: (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : a.counselorNote,
      handledBy: takeOver ? me : a.handledBy ?? me,
      contactMethod: contact ?? a.contactMethod,
      contactedAt: contact == null ? a.contactedAt : DateTime.now(),
      resolutionNote: resolutionNote ?? a.resolutionNote,
    );
    _mirror(alerts[i]);
    _changed();
  }

  // ------------------------------------------------------- appointments
  void addAppointment(Appointment a) {
    appointments.insert(0, a);
    _mirrorAppointment(a);
    _changed();
  }

  String newAppointmentId() => _id('appt');

  void decideAppointment(
    String id,
    AppointmentStatus status,
    String? note, {
    String? meetLink,
    String? calendarEventLink,
    String? calendarEventId,
    String? handledBy,
    DateTime? start,
    SessionMode? mode,
  }) {
    final i = appointments.indexWhere((a) => a.id == id);
    if (i == -1) return;
    appointments[i] = appointments[i].copyWith(
      status: status,
      counselorNote: (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : null,
      meetLink: meetLink,
      calendarEventLink: calendarEventLink,
      calendarEventId: calendarEventId,
      handledBy: handledBy,
      preferredDate: start,
      mode: mode,
    );
    _mirrorAppointment(appointments[i]);
    _changed();
  }

  void setOutcome(String id, AppointmentOutcome outcome) {
    final i = appointments.indexWhere((a) => a.id == id);
    if (i == -1) return;
    appointments[i] = appointments[i].copyWith(outcome: outcome);
    _mirrorAppointment(appointments[i]);
    _changed();
  }

  void rescheduleAppointment(String id, DateTime start, String? note) {
    final i = appointments.indexWhere((a) => a.id == id);
    if (i == -1) return;
    appointments[i] = appointments[i].copyWith(
      preferredDate: start,
      counselorNote: (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : null,
    );
    _changed();
  }

  // -------------------------------------------------------------- notes
  Stream<List<SessionNote>> watchNotes(String studentId) async* {
    List<SessionNote> current() =>
        notes.where((n) => n.studentId == studentId).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    yield current();
    await for (final _ in _changes.stream) {
      yield current();
    }
  }

  void addNote(
    String studentId,
    String authorId,
    String body, {
    String? appointmentId,
    DateTime? at,
  }) {
    final now = at ?? DateTime.now();
    notes.add(
      SessionNote(
        id: _id('note'),
        studentId: studentId,
        appointmentId: appointmentId,
        authorId: authorId,
        body: body.trim(),
        createdAt: now,
        updatedAt: now,
      ),
    );
    _changed();
  }

  void updateNote(String id, String body) {
    final i = notes.indexWhere((n) => n.id == id);
    if (i == -1) return;
    notes[i] = notes[i].copyWith(body: body.trim(), updatedAt: DateTime.now());
    _changed();
  }

  void deleteNote(String id) {
    notes.removeWhere((n) => n.id == id);
    _changed();
  }

  // --------------------------------------------------------------- chat
  String threadIdForStudent(String studentId) {
    for (final t in threads) {
      if (t.studentId == studentId) return t.id;
    }
    final t = CounselorThread(
      id: _id('thread'),
      studentId: studentId,
      lastMessageAt: DateTime.now(),
    );
    threads.insert(0, t);
    _messages[t.id] = [];
    _changed();
    return t.id;
  }

  List<ThreadMessage> messagesIn(String threadId) =>
      List.unmodifiable(_messages[threadId] ?? const []);

  Stream<List<ThreadMessage>> watchMessages(String threadId) async* {
    yield messagesIn(threadId);
    await for (final _ in _changes.stream) {
      yield messagesIn(threadId);
    }
  }

  Stream<CounselorThread?> watchThread(String threadId) async* {
    CounselorThread? find() {
      for (final t in threads) {
        if (t.id == threadId) return t;
      }
      return null;
    }

    yield find();
    await for (final _ in _changes.stream) {
      yield find();
    }
  }

  void markRead(String threadId, {bool byCounselor = true}) {
    final i = threads.indexWhere((t) => t.id == threadId);
    if (i == -1) return;
    final t = threads[i];
    final now = DateTime.now();
    threads[i] = CounselorThread(
      id: t.id,
      studentId: t.studentId,
      lastMessageAt: t.lastMessageAt,
      lastMessagePreview: t.lastMessagePreview,
      lastSenderId: t.lastSenderId,
      studentReadAt: byCounselor ? t.studentReadAt : now,
      counselorReadAt: byCounselor ? now : t.counselorReadAt,
    );
    _changed();
  }

  /// The automatic out-of-office reply, at most once every 4 hours.
  void _autoReply(String threadId, DateTime at) {
    final rows = tables.rows('office_settings');
    if (rows.isEmpty) return;
    final s = OfficeSettings.fromRow(rows.first);
    final list = _messages[threadId]!;
    final recently = list.any(
      (m) => m.isAuto && at.difference(m.createdAt).inHours < 4,
    );
    if (!s.isAway(at) || recently) return;
    list.add(
      ThreadMessage(
        id: _id('msg'),
        threadId: threadId,
        senderId: rows.first['updated_by'] as String? ?? counselorId,
        body: s.message,
        createdAt: at.add(const Duration(milliseconds: 1)),
        isAuto: true,
      ),
    );
  }

  void send(String threadId, String senderId, String body, {DateTime? at}) {
    final now = at ?? DateTime.now();
    (_messages[threadId] ??= []).add(
      ThreadMessage(
        id: _id('msg'),
        threadId: threadId,
        senderId: senderId,
        body: body,
        createdAt: now,
      ),
    );
    final i = threads.indexWhere((t) => t.id == threadId);
    if (i != -1) {
      final t = threads.removeAt(i);
      threads.insert(
        0,
        CounselorThread(
          id: t.id,
          studentId: t.studentId,
          lastMessageAt: now,
          lastMessagePreview: body.length > 140 ? body.substring(0, 140) : body,
          lastSenderId: senderId,
          studentReadAt: t.studentReadAt,
          counselorReadAt: t.counselorReadAt,
        ),
      );
      if (senderId == t.studentId) _autoReply(threadId, now);
    }
    _changed();
  }

  // --------------------------------------------------------------- seed
  void _seed() {
    final now = DateTime.now();
    DateTime ago(Duration d) => now.subtract(d);
    DateTime at(int days, int hour) =>
        DateTime(now.year, now.month, now.day + days, hour);

    for (final p in const [
      UserProfile(
        id: counselorId,
        fullName: 'Ms. Aurine',
        studentId: '',
        course: 'WVSU Guidance Office',
        email: 'counselor@demo',
        role: UserRole.counselor,
      ),
      UserProfile(
        id: 'demo-counselor-2',
        fullName: 'Mr. Paolo Lim',
        studentId: '',
        course: 'WVSU Guidance Office',
        email: 'counselor2@demo',
        role: UserRole.counselor,
      ),
      UserProfile(
        id: 'demo-s1',
        fullName: 'Maria Santos',
        studentId: '2023-10418',
        course: 'BSEd English',
        email: 'maria.santos@demo',
      ),
      UserProfile(
        id: 'demo-s2',
        fullName: 'Juan Dela Cruz',
        studentId: '2022-08731',
        course: 'BS Information Technology',
        email: 'juan.delacruz@demo',
      ),
      UserProfile(
        id: 'demo-s3',
        fullName: 'Ana Reyes',
        studentId: '2024-02265',
        course: 'BS Psychology',
        email: 'ana.reyes@demo',
      ),
    ]) {
      profiles[p.id] = p;
    }

    alerts.addAll([
      CrisisAlert(
        id: _id('alert'),
        studentId: 'demo-s1',
        source: CrisisSource.keyword,
        status: CrisisAlertStatus.newAlert,
        createdAt: ago(const Duration(minutes: 12)),
        excerpt:
            "I don't see the point of anything anymore. I don't want to be "
            'here.',
      ),
      CrisisAlert(
        id: _id('alert'),
        studentId: 'demo-s2',
        source: CrisisSource.ai,
        status: CrisisAlertStatus.acknowledged,
        handledBy: 'demo-counselor-2',
        createdAt: ago(const Duration(hours: 3)),
        excerpt:
            "Everything is piling up and I haven't slept properly in days. "
            'I feel like I am drowning.',
      ),
    ]);

    appointments.addAll([
      Appointment(
        id: _id('appt'),
        userId: 'demo-s1',
        type: AppointmentType.crisis,
        subject: 'I need to talk to someone soon',
        preferredDate: at(0, 15),
        createdAt: ago(const Duration(minutes: 10)),
      ),
      Appointment(
        id: _id('appt'),
        userId: 'demo-s3',
        type: AppointmentType.personal,
        subject: 'Feeling overwhelmed with family issues',
        description:
            'Things at home have been hard and it is affecting my classes.',
        preferredDate: at(1, 10),
        createdAt: ago(const Duration(hours: 5)),
      ),
      Appointment(
        id: _id('appt'),
        userId: 'demo-s2',
        type: AppointmentType.academic,
        subject: 'Thesis stress and time management',
        preferredDate: at(2, 14),
        createdAt: ago(const Duration(days: 1)),
      ),
      // A session that already happened, for history and the calendar.
      Appointment(
        id: 'appt-past-1',
        userId: 'demo-s2',
        type: AppointmentType.personal,
        subject: 'Trouble sleeping before exams',
        preferredDate: at(-6, 9),
        createdAt: ago(const Duration(days: 9)),
        status: AppointmentStatus.confirmed,
        handledBy: counselorId,
        meetLink: 'https://meet.google.com/',
      ),
    ]);
    alerts.forEach(_mirror);
    appointments.forEach(_mirrorAppointment);
    for (final p in profiles.values.where((p) => p.isCounselor)) {
      tables.add('profiles', {
        'id': p.id,
        'full_name': p.fullName,
        'email': p.email,
        'role': 'counselor',
      });
    }
    tables.add('crisis_alert_events', {
      'alert_id': alerts.last.id,
      'actor_id': 'demo-counselor-2',
      'status': 'acknowledged',
      'created_at': ago(
        const Duration(hours: 2, minutes: 45),
      ).toIso8601String(),
    });
    tables.add('office_settings', {
      'id': 1,
      'out_of_office': false,
      'ooo_message': '',
      'ooo_until': null,
      'updated_by': null,
    });
    tables.add('handoff_requests', {
      'student_id': 'demo-s3',
      'status': 'open',
      'created_at': ago(const Duration(minutes: 5)).toIso8601String(),
    });
    tables.add('student_assignments', {
      'student_id': 'demo-s2',
      'counselor_id': counselorId,
    });
    tables.add('peer_facilitators', {
      'user_id': 'demo-s3',
      'display_name': 'Ana Reyes',
      'bio': 'BS Psychology. Happy to listen about school and adjusting.',
      'active': true,
    });

    addNote(
      'demo-s2',
      counselorId,
      'First session. Reports 4–5 hours of sleep during exam weeks, worries '
          'about thesis deadlines. No safety concerns raised. Agreed to try '
          'a fixed wind-down routine and check in next week.',
      appointmentId: 'appt-past-1',
      at: at(-6, 10),
    );

    final t2 = threadIdForStudent('demo-s2');
    send(
      t2,
      counselorId,
      "Hi Juan, it's Ms. Aurine from the Guidance Office. I saw you've been "
      'having a rough week. How are you holding up today?',
      at: ago(const Duration(hours: 2, minutes: 40)),
    );
    send(
      t2,
      'demo-s2',
      'Hi po. A bit better today, but I still cannot sleep well. Can we talk '
          'this week?',
      at: ago(const Duration(hours: 2)),
    );
  }

  @override
  void dispose() {
    tables.dispose();
    _changes.close();
    super.dispose();
  }
}

class DemoCounselorService extends CounselorService {
  DemoCounselorService(this._store, this._auth) {
    _store.addListener(notifyListeners);
  }

  final DemoStore _store;
  final AuthService _auth;

  String get _me => _auth.currentUser?.id ?? DemoStore.counselorId;

  @override
  List<CrisisAlert> get alerts => _store.alerts;
  @override
  List<Appointment> get appointments => _store.appointments;
  @override
  List<CounselorThread> get threads => _store.threads;
  @override
  UserProfile? student(String id) => _store.profiles[id];

  @override
  List<UserProfile> get roster =>
      _store.profiles.values.where((p) => p.role == UserRole.student).toList()
        ..sort((a, b) => a.fullName.compareTo(b.fullName));

  @override
  Future<void> refreshRoster() async {}

  @override
  Future<bool> updateAlert(
    String alertId,
    CrisisAlertStatus status, {
    String? note,
    ContactMethod? contact,
    String? resolutionNote,
  }) async {
    final owner = alerts.firstWhere((a) => a.id == alertId).handledBy;
    if (owner != null && owner != _me) return false;
    _store.updateAlert(
      alertId,
      status,
      note,
      me: _me,
      contact: contact,
      resolutionNote: resolutionNote,
    );
    return true;
  }

  @override
  Future<bool> claimAlert(String alertId, {bool takeOver = false}) async =>
      _store.claimAlert(alertId, _me, takeOver: takeOver);

  @override
  Future<void> setOutcome(
    String appointmentId,
    AppointmentOutcome outcome,
  ) async => _store.setOutcome(appointmentId, outcome);

  @override
  Future<void> decideAppointment(
    String appointmentId,
    AppointmentStatus status, {
    String? note,
    String? meetLink,
    String? calendarEventLink,
    String? calendarEventId,
    DateTime? start,
    SessionMode? mode,
  }) async => _store.decideAppointment(
    appointmentId,
    status,
    note,
    meetLink: meetLink,
    calendarEventLink: calendarEventLink,
    calendarEventId: calendarEventId,
    handledBy: _me,
    start: start,
    mode: mode,
  );

  @override
  Future<void> rescheduleAppointment(
    String appointmentId,
    DateTime start, {
    String? note,
  }) async => _store.rescheduleAppointment(appointmentId, start, note);

  @override
  Future<void> cancelAppointment(String appointmentId, {String? note}) async =>
      _store.decideAppointment(
        appointmentId,
        AppointmentStatus.cancelled,
        note,
      );

  @override
  void dispose() {
    _store.removeListener(notifyListeners);
    super.dispose();
  }
}

class DemoCounselorChatRepository extends CounselorChatRepository {
  DemoCounselorChatRepository(this._store, this._auth);

  final DemoStore _store;
  final AuthService _auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  Future<String> threadIdForStudent(String studentId) async =>
      _store.threadIdForStudent(studentId);

  @override
  Stream<List<ThreadMessage>> messages(String threadId) =>
      _store.watchMessages(threadId);

  @override
  Future<void> send({required String threadId, required String body}) async {
    final me = currentUserId;
    if (me == null) throw Exception('Please log in again.');
    _store.send(threadId, me, body);
  }

  @override
  Stream<CounselorThread?> watchThread(String threadId) =>
      _store.watchThread(threadId);

  @override
  Future<void> markRead(String threadId) async => _store.markRead(
    threadId,
    byCounselor: _auth.currentUser?.isCounselor ?? false,
  );
}

class DemoCrisisAlertReporter extends CrisisAlertReporter {
  DemoCrisisAlertReporter(this._store, this._auth);

  final DemoStore _store;
  final AuthService _auth;

  @override
  Future<void> save({
    required CrisisSource source,
    required String excerpt,
    required String ref,
  }) async {
    final me = _auth.currentUser;
    if (me == null) return;
    _store.addAlert(me.id, source, excerpt);
  }
}

class DemoSessionNotesRepository implements SessionNotesRepository {
  DemoSessionNotesRepository(this._store, this._auth);

  final DemoStore _store;
  final AuthService _auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  Stream<List<SessionNote>> watch(String studentId) =>
      _store.watchNotes(studentId);

  @override
  Future<void> add({
    required String studentId,
    required String body,
    String? appointmentId,
  }) async {
    final me = currentUserId;
    if (me == null) throw Exception('Please sign in again.');
    _store.addNote(studentId, me, body, appointmentId: appointmentId);
  }

  @override
  Future<void> update(String noteId, String body) async =>
      _store.updateNote(noteId, body);

  @override
  Future<void> delete(String noteId) async => _store.deleteNote(noteId);
}

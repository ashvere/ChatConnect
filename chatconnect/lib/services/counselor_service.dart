import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/appointment.dart';
import '../models/counselor_thread.dart';
import '../models/crisis_alert.dart';
import '../models/user_profile.dart';
import 'auth_service.dart';

/// Everything the counselor's inbox shows: crisis alerts, appointment
/// requests and student chat threads. Lists are newest first.
///
/// Two implementations: [SupabaseCounselorService] (real, live) and
/// DemoCounselorService (offline sample data, see services/demo/).
abstract class CounselorService extends ChangeNotifier {
  List<CrisisAlert> get alerts;
  List<Appointment> get appointments;
  List<CounselorThread> get threads;

  /// Set when the live connection drops.
  String? get error => null;

  UserProfile? student(String id);

  /// Every student account, A–Z by name. Loaded when a counselor signs in;
  /// call [refreshRoster] to reload.
  List<UserProfile> get roster;
  Future<void> refreshRoster();

  /// Makes sure [student] can return these profiles (e.g. note authors).
  void ensureProfiles(Iterable<String> ids) {}

  /// Takes ownership of an alert (and acknowledges it if it was new).
  /// Returns false if another counselor already took it, unless [takeOver].
  Future<bool> claimAlert(String alertId, {bool takeOver = false});

  /// Moves an alert on, taking it first if nobody has. [contact] logs a
  /// contact attempt; resolving needs a [resolutionNote]. Returns false if
  /// another counselor has it.
  Future<bool> updateAlert(
    String alertId,
    CrisisAlertStatus status, {
    String? note,
    ContactMethod? contact,
    String? resolutionNote,
  });

  /// [meetLink]/[calendarEventLink] come from the Google Meet created when
  /// confirming (see MeetScheduler).
  Future<void> decideAppointment(
    String appointmentId,
    AppointmentStatus status, {
    String? note,
    String? meetLink,
    String? calendarEventLink,
    String? calendarEventId,
    DateTime? start,
    SessionMode? mode,
  });

  /// Moves a session to [start]. [note] is shown to the student.
  Future<void> rescheduleAppointment(
    String appointmentId,
    DateTime start, {
    String? note,
  });

  /// Calls off a confirmed session. [note] is shown to the student.
  Future<void> cancelAppointment(String appointmentId, {String? note});

  /// Records how a confirmed session turned out.
  Future<void> setOutcome(String appointmentId, AppointmentOutcome outcome);

  /// [counselorId]'s confirmed session that overlaps one starting at
  /// [start], if any. The database refuses the overlap too.
  Appointment? conflict(
    String counselorId,
    DateTime start, {
    String? exceptId,
  }) {
    final end = start.add(Appointment.sessionLength);
    for (final a in appointments) {
      if (a.id == exceptId ||
          a.status != AppointmentStatus.confirmed ||
          a.handledBy != counselorId) {
        continue;
      }
      final aEnd = a.preferredDate.add(Appointment.sessionLength);
      if (a.preferredDate.isBefore(end) && aEnd.isAfter(start)) return a;
    }
    return null;
  }

  /// A counselor's (or anyone's) name, for "handled by".
  String personName(String? id, {String fallback = 'A counselor'}) {
    final name = id == null ? '' : student(id)?.fullName ?? '';
    return name.isEmpty ? fallback : name;
  }

  String studentName(String id) {
    final name = student(id)?.fullName ?? '';
    return name.isEmpty ? 'Student' : name;
  }

  List<CrisisAlert> get openAlerts => alerts.where((a) => a.isOpen).toList();
  int get newAlertCount =>
      alerts.where((a) => a.status == CrisisAlertStatus.newAlert).length;
  int get pendingAppointmentCount =>
      appointments.where((a) => a.status == AppointmentStatus.pending).length;
  int get unreadThreads => threads.where((t) => t.unread).length;
  int get threadsAwaitingReply =>
      threads.where((t) => t.awaitingCounselor).length;

  /// Red badge on the Inbox tab.
  int get inboxBadge => newAlertCount + pendingAppointmentCount;
}

/// Live version backed by Supabase Realtime. Only subscribes while a
/// counselor is signed in.
class SupabaseCounselorService extends CounselorService {
  SupabaseCounselorService(this._client, this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final SupabaseClient _client;
  final AuthService _auth;

  final _subs = <StreamSubscription<dynamic>>[];
  bool _active = false;

  List<CrisisAlert> _alerts = [];
  List<Appointment> _appointments = [];
  List<CounselorThread> _threads = [];
  final _students = <String, UserProfile>{};
  final _loadingStudents = <String>{};
  List<UserProfile> _roster = [];
  String? _error;

  @override
  List<CrisisAlert> get alerts => _alerts;
  @override
  List<Appointment> get appointments => _appointments;
  @override
  List<CounselorThread> get threads => _threads;
  @override
  String? get error => _error;
  @override
  UserProfile? student(String id) => _students[id];
  @override
  List<UserProfile> get roster => _roster;

  @override
  Future<void> refreshRoster() async {
    if (!_active) return;
    try {
      final rows = await _client
          .from('profiles')
          .select()
          .eq('role', 'student')
          .order('full_name')
          .limit(1000);
      _roster = rows.map(UserProfile.fromRow).toList();
      for (final p in _roster) {
        _students[p.id] = p;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Could not load the student list: $e');
    }
  }

  @override
  void ensureProfiles(Iterable<String> ids) => _loadStudents(ids);

  void _onAuthChanged() {
    final shouldBeActive = _auth.currentUser?.isCounselor ?? false;
    if (shouldBeActive == _active) return;
    _active = shouldBeActive;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _alerts = [];
    _appointments = [];
    _threads = [];
    _students.clear();
    _roster = [];
    _error = null;
    if (_active) {
      _subscribe();
      refreshRoster();
    }
    notifyListeners();
  }

  void _subscribe() {
    void onError(Object e) {
      _error = 'Lost connection to the server. Reopen the app to retry.';
      debugPrint('CounselorService stream error: $e');
      notifyListeners();
    }

    _subs.add(
      _client
          .from('crisis_alerts')
          .stream(primaryKey: ['id'])
          .order('created_at')
          .limit(1000)
          .listen((rows) {
            _alerts = rows.map(CrisisAlert.fromRow).toList();
            _afterUpdate([
              for (final a in _alerts) ...[a.studentId, ?a.handledBy],
            ]);
          }, onError: onError),
    );
    _subs.add(
      _client
          .from('appointments')
          .stream(primaryKey: ['id'])
          .order('created_at')
          .limit(1000)
          .listen((rows) {
            _appointments = rows.map(Appointment.fromRow).toList();
            _afterUpdate([
              for (final a in _appointments) ...[a.userId, ?a.handledBy],
            ]);
          }, onError: onError),
    );
    _subs.add(
      _client
          .from('counselor_threads')
          .stream(primaryKey: ['id'])
          .order('last_message_at')
          .limit(200)
          .listen((rows) {
            _threads = rows.map(CounselorThread.fromRow).toList();
            _afterUpdate(_threads.map((t) => t.studentId));
          }, onError: onError),
    );
  }

  void _afterUpdate(Iterable<String> studentIds) {
    _error = null;
    notifyListeners();
    _loadStudents(studentIds);
  }

  Future<void> _loadStudents(Iterable<String> ids) async {
    final missing = ids
        .where(
          (id) => !_students.containsKey(id) && !_loadingStudents.contains(id),
        )
        .toSet()
        .toList();
    if (missing.isEmpty) return;
    _loadingStudents.addAll(missing);
    try {
      final rows = await _client
          .from('profiles')
          .select()
          .inFilter('id', missing);
      for (final row in rows) {
        final p = UserProfile.fromRow(row);
        _students[p.id] = p;
      }
      // Nothing new: don't rebuild, which would ask for the same ids again.
      if (rows.isNotEmpty) notifyListeners();
    } catch (e) {
      debugPrint('Could not load student profiles: $e');
    } finally {
      _loadingStudents.removeAll(missing);
    }
  }

  CrisisAlert? _alert(String id) {
    for (final a in _alerts) {
      if (a.id == id) return a;
    }
    return null;
  }

  @override
  Future<bool> claimAlert(String alertId, {bool takeOver = false}) async {
    final isNew = _alert(alertId)?.status == CrisisAlertStatus.newAlert;
    var query = _client
        .from('crisis_alerts')
        .update({
          'handled_by': _client.auth.currentUser?.id,
          if (isNew) 'status': CrisisAlertStatus.acknowledged.dbValue,
        })
        .eq('id', alertId);
    // Only one counselor can claim it, even if two press at once.
    if (!takeOver) query = query.isFilter('handled_by', null);
    final rows = await query.select('id');
    return rows.isNotEmpty;
  }

  @override
  Future<void> setOutcome(
    String appointmentId,
    AppointmentOutcome outcome,
  ) async {
    await _client
        .from('appointments')
        .update({'outcome': outcome.dbValue})
        .eq('id', appointmentId);
  }

  @override
  Future<bool> updateAlert(
    String alertId,
    CrisisAlertStatus status, {
    String? note,
    ContactMethod? contact,
    String? resolutionNote,
  }) async {
    final me = _client.auth.currentUser?.id;
    final rows = await _client
        .from('crisis_alerts')
        .update({
          'status': status.dbValue,
          'handled_by': me,
          if (contact != null) ...{
            'contact_method': contact.dbValue,
            'contacted_at': DateTime.now().toUtc().toIso8601String(),
          },
          'resolution_note': ?resolutionNote?.trim(),
          if (note != null && note.trim().isNotEmpty)
            'counselor_note': note.trim(),
        })
        .eq('id', alertId)
        // Mine or nobody's: never someone else's.
        .or('handled_by.is.null,handled_by.eq.$me')
        .select('id');
    return rows.isNotEmpty;
  }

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
  }) async {
    await _client
        .from('appointments')
        .update({
          'status': status.name,
          'handled_by': _client.auth.currentUser?.id,
          if (note != null && note.trim().isNotEmpty)
            'counselor_note': note.trim(),
          'meet_link': ?meetLink,
          'calendar_event_link': ?calendarEventLink,
          'calendar_event_id': ?calendarEventId,
          'preferred_at': ?start?.toUtc().toIso8601String(),
          'session_mode': ?mode?.dbValue,
        })
        .eq('id', appointmentId);
  }

  @override
  Future<void> rescheduleAppointment(
    String appointmentId,
    DateTime start, {
    String? note,
  }) async {
    await _client
        .from('appointments')
        .update({
          'preferred_at': start.toUtc().toIso8601String(),
          if (note != null && note.trim().isNotEmpty)
            'counselor_note': note.trim(),
        })
        .eq('id', appointmentId);
  }

  @override
  Future<void> cancelAppointment(String appointmentId, {String? note}) async {
    await _client
        .from('appointments')
        .update({
          'status': AppointmentStatus.cancelled.name,
          if (note != null && note.trim().isNotEmpty)
            'counselor_note': note.trim(),
        })
        .eq('id', appointmentId);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

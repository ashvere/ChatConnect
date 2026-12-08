import 'dart:async';

import 'package:flutter/foundation.dart';

import '../constants/crisis_contacts.dart';
import '../models/appointment.dart';
import '../models/crisis_alert.dart';
import '../models/office.dart';
import '../models/user_profile.dart';
import 'auth_service.dart';
import 'office_report.dart';
import 'table_store.dart';

/// Guidance Office tools beyond the inbox: availability, out-of-office,
/// "talk to a human" requests, assignments, referrals, Peer Facilitators,
/// access log and reports. Counselor app only.
class OfficeService extends ChangeNotifier {
  OfficeService(this._db, this._auth) {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final TableStore _db;
  final AuthService _auth;
  final _subs = <StreamSubscription<dynamic>>[];
  String? _activeFor;

  OfficeSettings settings = const OfficeSettings();
  List<WorkHours> hours = [];
  List<BlockedTime> blocks = [];
  List<HandoffRequest> handoffs = [];
  List<PeerFacilitator> peers = [];

  /// Students who asked for their account to be deleted, and when.
  Map<String, DateTime> deletionRequests = {};
  List<UserProfile> counselors = [];
  Map<String, String> _assigned = {};
  Map<String, CounselorStatus> _statuses = {};
  List<StudentFlag> _flags = [];
  Map<String, String> _years = {};
  Map<String, Set<String>> _tags = {};
  List<QuickReply> quickReplies = [];

  /// Tables whose live connection failed.
  final _failed = <String>{};
  String? get error => _failed.isEmpty
      ? null
      : 'Some Guidance Office tools are not loading. Check your connection, '
            'then reload the page.';

  String? get me => _activeFor;
  String _requireMe() => me ?? (throw Exception('Please sign in again.'));

  List<HandoffRequest> get activeHandoffs =>
      handoffs.where((h) => h.isActive).toList()..sort(
        (a, b) => a.isOpen != b.isOpen
            ? (a.isOpen ? -1 : 1)
            : a.createdAt.compareTo(b.createdAt),
      );
  int get openHandoffCount => handoffs.where((h) => h.isOpen).length;

  String? assignedTo(String studentId) => _assigned[studentId];

  PeerFacilitator? peer(String userId) {
    for (final p in peers) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  List<WorkHours> get myHours =>
      hours.where((h) => h.counselorId == me).toList()..sort(
        (a, b) => a.weekday != b.weekday
            ? a.weekday - b.weekday
            : a.startMin - b.startMin,
      );
  List<BlockedTime> get myBlocks =>
      blocks.where((b) => b.counselorId == me).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  void _onAuthChanged() {
    final user = _auth.currentUser;
    final id = (user?.isCounselor ?? false) ? user!.id : null;
    if (id == _activeFor) return;
    _activeFor = id;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    settings = const OfficeSettings();
    hours = [];
    blocks = [];
    handoffs = [];
    peers = [];
    deletionRequests = {};
    counselors = [];
    _assigned = {};
    _statuses = {};
    _flags = [];
    _years = {};
    _tags = {};
    quickReplies = [];
    _failed.clear();
    _lastLogKey = null;
    if (id != null) _subscribe();
    notifyListeners();
  }

  void _subscribe() {
    void listen(
      String table,
      void Function(List<Row> rows) apply, {
      List<String> key = const ['id'],
    }) {
      _subs.add(
        _db
            .watch(table, key: key)
            .listen(
              (rows) {
                apply(rows);
                _failed.remove(table);
                notifyListeners();
              },
              onError: (Object e) {
                debugPrint('OfficeService $table stream error: $e');
                _failed.add(table);
                notifyListeners();
              },
            ),
      );
    }

    listen('office_settings', (rows) {
      if (rows.isNotEmpty) settings = OfficeSettings.fromRow(rows.first);
    });
    listen(
      'counselor_hours',
      (rows) => hours = rows.map(WorkHours.fromRow).toList(),
    );
    listen(
      'counselor_blocks',
      (rows) => blocks = rows.map(BlockedTime.fromRow).toList(),
    );
    listen(
      'handoff_requests',
      (rows) => handoffs = rows.map(HandoffRequest.fromRow).toList(),
    );
    listen(
      'peer_facilitators',
      (rows) => peers = rows.map(PeerFacilitator.fromRow).toList(),
      key: const ['user_id'],
    );
    listen(
      'account_deletion_requests',
      (rows) => deletionRequests = {
        for (final r in rows)
          r['student_id'] as String: DateTime.parse(
            r['requested_at'] as String,
          ).toLocal(),
      },
      key: const ['student_id'],
    );
    listen(
      'student_assignments',
      (rows) => _assigned = {
        for (final r in rows)
          r['student_id'] as String: r['counselor_id'] as String,
      },
      key: const ['student_id'],
    );
    listen(
      'counselor_status',
      (rows) => _statuses = {
        for (final r in rows)
          r['counselor_id'] as String: CounselorStatus.fromRow(r),
      },
      key: const ['counselor_id'],
    );
    listen(
      'student_flags',
      (rows) => _flags = rows.map(StudentFlag.fromRow).toList(),
    );
    listen(
      'student_office_info',
      (rows) => _years = {
        for (final r in rows)
          r['student_id'] as String: r['year_level'] as String? ?? '',
      },
      key: const ['student_id'],
    );
    listen('appointment_tags', (rows) {
      _tags = {};
      for (final r in rows) {
        (_tags[r['appointment_id'] as String] ??= {}).add(r['tag'] as String);
      }
    });
    listen(
      'quick_replies',
      (rows) => quickReplies = rows
          .where((r) => r['counselor_id'] == me)
          .map(QuickReply.fromRow)
          .toList(),
    );
    _loadCounselors();
  }

  Future<void> _loadCounselors() async {
    try {
      final rows = await _db.select('profiles', match: {'role': 'counselor'});
      counselors = rows.map(UserProfile.fromRow).toList()
        ..sort((a, b) => a.fullName.compareTo(b.fullName));
      notifyListeners();
    } catch (e) {
      debugPrint('Could not load counselors: $e');
    }
  }

  // -------------------------------------------------------- availability
  Future<void> addHours(int weekday, int startMin, int endMin) =>
      _db.insert('counselor_hours', {
        'counselor_id': _requireMe(),
        'weekday': weekday,
        'start_min': startMin,
        'end_min': endMin,
      });

  Future<void> removeHours(String id) =>
      _db.delete('counselor_hours', {'id': id});

  Future<void> addBlock(DateTime start, DateTime end, String reason) =>
      _db.insert('counselor_blocks', {
        'counselor_id': _requireMe(),
        'starts_at': start.toUtc().toIso8601String(),
        'ends_at': end.toUtc().toIso8601String(),
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      });

  Future<void> removeBlock(String id) =>
      _db.delete('counselor_blocks', {'id': id});

  /// Why [start] doesn't suit this counselor's own calendar, or null.
  /// A warning only: the counselor can still go ahead.
  String? availabilityWarning(DateTime start) {
    final end = start.add(Appointment.sessionLength);
    for (final b in myBlocks) {
      if (b.start.isBefore(end) && b.end.isAfter(start)) {
        return 'You blocked this time'
            '${b.reason == null ? '' : ' (${b.reason})'}.';
      }
    }
    if (myHours.isEmpty) return null;
    final from = start.hour * 60 + start.minute;
    final to = from + Appointment.sessionLength.inMinutes;
    final inside = myHours.any(
      (h) => h.weekday == start.weekday && h.startMin <= from && h.endMin >= to,
    );
    return inside ? null : 'This is outside your office hours.';
  }

  // -------------------------------------------------- status and routing
  CounselorStatus statusOf(String? id) =>
      _statuses[id] ?? const CounselorStatus();
  CounselorStatus get myStatus => statusOf(me);

  Future<void> saveStatus({
    Presence? presence,
    (int?,)? maxStudents,
    String? courses,
  }) => _db.upsert('counselor_status', {
    'counselor_id': _requireMe(),
    // Only what changed, so one setting never overwrites another.
    'status': ?presence?.name,
    if (maxStudents != null) 'max_students': maxStudents.$1,
    'courses': ?courses?.trim(),
  }, onConflict: 'counselor_id');

  Future<void> saveAutoAssign(String mode) async {
    // updated_by is also who an automatic reply is sent as.
    final changed = await _db.update(
      'office_settings',
      {'id': 1},
      {'auto_assign': mode, 'updated_by': _requireMe()},
    );
    if (changed.isEmpty) throw Exception('Settings could not be saved.');
  }

  int studentCount(String counselorId) =>
      _assigned.values.where((c) => c == counselorId).length;

  // ------------------------------------------------- flags, year and tags
  List<StudentFlag> flagsOf(String studentId) =>
      _flags.where((f) => f.studentId == studentId).toList();

  Future<void> addFlag(String studentId, String label) => _db.insert(
    'student_flags',
    {'student_id': studentId, 'label': label.trim(), 'added_by': _requireMe()},
  );

  Future<void> removeFlag(String id) => _db.delete('student_flags', {'id': id});

  String yearOf(String studentId) => _years[studentId] ?? '';

  Future<void> setYear(String studentId, String year) => _db.upsert(
    'student_office_info',
    {'student_id': studentId, 'year_level': year, 'updated_by': _requireMe()},
    onConflict: 'student_id',
  );

  Set<String> tagsOf(String appointmentId) => _tags[appointmentId] ?? const {};

  Future<void> toggleTag(String appointmentId, String tag) =>
      tagsOf(appointmentId).contains(tag)
      ? _db.delete('appointment_tags', {
          'appointment_id': appointmentId,
          'tag': tag,
        })
      : _db.insert('appointment_tags', {
          'appointment_id': appointmentId,
          'tag': tag,
          'added_by': _requireMe(),
        });

  // --------------------------------------------------------- quick replies
  Future<void> addQuickReply(String body) => _db.insert('quick_replies', {
    'counselor_id': _requireMe(),
    'body': body.trim(),
  });

  Future<void> removeQuickReply(String id) =>
      _db.delete('quick_replies', {'id': id});

  // ------------------------------------------------------- out of office
  /// Added to every automatic reply, so students always get it.
  static final contactsFooter =
      '\n\nIf you need help right now:\n'
      '${CrisisContacts.all.where((c) => c.phone != null).map((c) => '• ${c.label}: ${c.phone}').join('\n')}';

  /// The reply as the counselor wrote it, without [contactsFooter].
  String get awayMessage {
    final at = settings.message.indexOf('\n\nIf you need help right now:');
    return at == -1 ? settings.message : settings.message.substring(0, at);
  }

  Future<void> saveOutOfOffice({
    required bool on,
    required String message,
    DateTime? until,
  }) async {
    final changed = await _db.update(
      'office_settings',
      {'id': 1},
      {
        'out_of_office': on,
        'ooo_message': message.trim().isEmpty
            ? ''
            : message.trim() + contactsFooter,
        'ooo_until': until?.toUtc().toIso8601String(),
        'updated_by': _requireMe(),
      },
    );
    if (changed.isEmpty) throw Exception('Settings could not be saved.');
  }

  // ----------------------------------------------------- talk to a human
  /// Returns false when another counselor already took it, or the student
  /// went back to Kai.
  Future<bool> acceptHandoff(String id) async => (await _db.update(
    'handoff_requests',
    {'id': id, 'status': 'open'},
    {'status': 'accepted', 'accepted_by': _requireMe()},
  )).isNotEmpty;

  Future<void> closeHandoff(String id) async {
    await _db.update('handoff_requests', {'id': id}, {'status': 'closed'});
  }

  // --------------------------------------------- assignment and referral
  Future<void> assign(String studentId, String counselorId) =>
      _db.upsert('student_assignments', {
        'student_id': studentId,
        'counselor_id': counselorId,
        'assigned_by': _requireMe(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'student_id');

  Future<void> unassign(String studentId) =>
      _db.delete('student_assignments', {'student_id': studentId});

  /// Records a referral. Referring to another counselor also reassigns the
  /// student to them.
  Future<void> refer(
    String studentId, {
    String? toCounselor,
    String? toOffice,
    required String reason,
  }) async {
    await _db.insert('referrals', {
      'student_id': studentId,
      'from_counselor': _requireMe(),
      'to_counselor': ?toCounselor,
      'to_office': ?toOffice,
      'reason': reason.trim(),
    });
    if (toCounselor != null) await assign(studentId, toCounselor);
  }

  Stream<List<Referral>> watchReferrals(String studentId) => _db
      .watch('referrals', column: 'student_id', value: studentId)
      .map(
        (rows) =>
            rows.map(Referral.fromRow).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  // --------------------------------------------------------------- peers
  Future<void> setPeer(
    String userId, {
    required bool active,
    required String name,
    String? bio,
  }) => _db.upsert('peer_facilitators', {
    'user_id': userId,
    'display_name': name, // the server uses the profile name instead
    'active': active,
    'added_by': _requireMe(),
    'bio': ?bio?.trim(),
  }, onConflict: 'user_id');

  // --------------------------------------------------------- alert history
  /// Newest first.
  Future<List<AlertEvent>> alertEvents(String alertId) async {
    final rows = await _db.select(
      'crisis_alert_events',
      match: {'alert_id': alertId},
      orderBy: 'created_at',
    );
    return rows.map(AlertEvent.fromRow).toList();
  }

  // ---------------------------------------------------------- access log
  DateTime? _lastLogAt;
  String? _lastLogKey;

  /// Notes that this counselor opened [studentId]'s record. Repeats within
  /// a minute (e.g. a rebuild) are not logged twice.
  Future<void> logAccess(String studentId, String action) async {
    final id = me;
    if (id == null) return;
    final key = '$studentId|$action';
    final now = DateTime.now();
    if (_lastLogKey == key &&
        now.difference(_lastLogAt!) < const Duration(minutes: 1)) {
      return;
    }
    _lastLogKey = key;
    _lastLogAt = now;
    try {
      await _db.insert('record_access_log', {
        'actor_id': id,
        'student_id': studentId,
        'action': action,
      });
    } catch (e) {
      _lastLogKey = null;
      debugPrint('Access log failed: $e');
    }
  }

  Stream<List<AccessLogEntry>> watchAccessLog(String studentId) => _db
      .watch('record_access_log', column: 'student_id', value: studentId)
      .map(
        (rows) =>
            rows.map(AccessLogEntry.fromRow).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );

  // -------------------------------------------------------------- reports
  Future<OfficeReport> report(DateTime from, DateTime to) async {
    final results = await Future.wait([
      _db.selectRange('appointments', 'created_at', from, to),
      _db.selectRange('crisis_alerts', 'created_at', from, to),
      // Actions on an alert can come after the period ends.
      _db.selectRange(
        'crisis_alert_events',
        'created_at',
        from,
        DateTime.now().add(const Duration(days: 1)),
      ),
      // Sessions that took place in the period.
      _db.selectRange('appointments', 'preferred_at', from, to),
    ]);
    return OfficeReport.from(
      appointments: results[0].map(Appointment.fromRow).toList(),
      alerts: results[1].map(CrisisAlert.fromRow).toList(),
      events: results[2].map(AlertEvent.fromRow).toList(),
      sessions: results[3].map(Appointment.fromRow).toList(),
      tagsOf: tagsOf,
      from: from,
      to: to,
    );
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

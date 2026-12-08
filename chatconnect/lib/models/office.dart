// Guidance Office records. Tables: supabase/migrations/
// 20261130000000_counselor_office.sql.

DateTime _date(Object? v) => DateTime.parse(v as String).toLocal();
DateTime? _dateOrNull(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

class OfficeSettings {
  const OfficeSettings({
    this.outOfOffice = false,
    this.message = '',
    this.until,
    this.autoAssign = 'off',
  });

  /// 'off', 'balanced' or 'course'.
  final String autoAssign;
  final bool outOfOffice;
  final String message;
  final DateTime? until;

  bool isAway(DateTime now) =>
      outOfOffice &&
      message.trim().isNotEmpty &&
      (until == null || until!.isAfter(now));

  factory OfficeSettings.fromRow(Map<String, dynamic> r) => OfficeSettings(
    outOfOffice: r['out_of_office'] as bool? ?? false,
    message: r['ooo_message'] as String? ?? '',
    until: _dateOrNull(r['ooo_until']),
    autoAssign: r['auto_assign'] as String? ?? 'off',
  );
}

/// A weekly working window. Minutes are from midnight; weekday 1 = Monday.
class WorkHours {
  const WorkHours({
    required this.id,
    required this.counselorId,
    required this.weekday,
    required this.startMin,
    required this.endMin,
  });

  final String id;
  final String counselorId;
  final int weekday;
  final int startMin;
  final int endMin;

  factory WorkHours.fromRow(Map<String, dynamic> r) => WorkHours(
    id: r['id'] as String,
    counselorId: r['counselor_id'] as String,
    weekday: r['weekday'] as int,
    startMin: r['start_min'] as int,
    endMin: r['end_min'] as int,
  );
}

class BlockedTime {
  const BlockedTime({
    required this.id,
    required this.counselorId,
    required this.start,
    required this.end,
    this.reason,
  });

  final String id;
  final String counselorId;
  final DateTime start;
  final DateTime end;
  final String? reason;

  factory BlockedTime.fromRow(Map<String, dynamic> r) => BlockedTime(
    id: r['id'] as String,
    counselorId: r['counselor_id'] as String,
    start: _date(r['starts_at']),
    end: _date(r['ends_at']),
    reason: r['reason'] as String?,
  );
}

/// A student asked Kai to step aside and talk to a person.
class HandoffRequest {
  const HandoffRequest({
    required this.id,
    required this.studentId,
    required this.status,
    required this.createdAt,
    this.acceptedBy,
  });

  final String id;
  final String studentId;

  /// 'open', 'accepted' or 'closed'.
  final String status;
  final DateTime createdAt;
  final String? acceptedBy;

  bool get isOpen => status == 'open';
  bool get isAccepted => status == 'accepted';
  bool get isActive => isOpen || isAccepted;

  factory HandoffRequest.fromRow(Map<String, dynamic> r) => HandoffRequest(
    id: r['id'] as String,
    studentId: r['student_id'] as String,
    status: r['status'] as String? ?? 'open',
    createdAt: _date(r['created_at']),
    acceptedBy: r['accepted_by'] as String?,
  );
}

class AlertEvent {
  const AlertEvent({
    required this.alertId,
    required this.status,
    required this.createdAt,
    this.actorId,
    this.note,
    this.contactMethod,
  });

  final String alertId;
  final String status;
  final DateTime createdAt;
  final String? actorId;
  final String? note;

  /// Set when this entry is a contact attempt: 'call', 'sms'…
  final String? contactMethod;

  factory AlertEvent.fromRow(Map<String, dynamic> r) => AlertEvent(
    alertId: r['alert_id'] as String,
    status: r['status'] as String,
    createdAt: _date(r['created_at']),
    actorId: r['actor_id'] as String?,
    note: r['note'] as String?,
    contactMethod: r['contact_method'] as String?,
  );
}

class Referral {
  const Referral({
    required this.fromCounselor,
    required this.reason,
    required this.createdAt,
    this.toCounselor,
    this.toOffice,
  });

  final String fromCounselor;
  final String? toCounselor;
  final String? toOffice;
  final String reason;
  final DateTime createdAt;

  factory Referral.fromRow(Map<String, dynamic> r) => Referral(
    fromCounselor: r['from_counselor'] as String,
    toCounselor: r['to_counselor'] as String?,
    toOffice: r['to_office'] as String?,
    reason: r['reason'] as String,
    createdAt: _date(r['created_at']),
  );
}

class AccessLogEntry {
  const AccessLogEntry({
    required this.actorId,
    required this.action,
    required this.createdAt,
  });

  final String actorId;
  final String action;
  final DateTime createdAt;

  factory AccessLogEntry.fromRow(Map<String, dynamic> r) => AccessLogEntry(
    actorId: r['actor_id'] as String,
    action: r['action'] as String,
    createdAt: _date(r['created_at']),
  );
}

enum Presence {
  online('Online'),
  dnd('Do not disturb'),
  offline('Offline');

  const Presence(this.label);
  final String label;
}

class CounselorStatus {
  const CounselorStatus({
    this.presence = Presence.online,
    this.maxStudents,
    this.courses = '',
  });

  final Presence presence;

  /// Most students automatic assignment gives this counselor; null = any.
  final int? maxStudents;

  /// Comma-separated course keywords this counselor covers.
  final String courses;

  factory CounselorStatus.fromRow(Map<String, dynamic> r) => CounselorStatus(
    presence: Presence.values.asNameMap()[r['status']] ?? Presence.online,
    maxStudents: r['max_students'] as int?,
    courses: r['courses'] as String? ?? '',
  );
}

class StudentFlag {
  const StudentFlag({
    required this.id,
    required this.studentId,
    required this.label,
  });

  final String id;
  final String studentId;
  final String label;

  factory StudentFlag.fromRow(Map<String, dynamic> r) => StudentFlag(
    id: r['id'] as String,
    studentId: r['student_id'] as String,
    label: r['label'] as String,
  );
}

class QuickReply {
  const QuickReply({required this.id, required this.body});

  final String id;
  final String body;

  factory QuickReply.fromRow(Map<String, dynamic> r) =>
      QuickReply(id: r['id'] as String, body: r['body'] as String);
}

class PeerFacilitator {
  const PeerFacilitator({
    required this.userId,
    required this.displayName,
    required this.bio,
    required this.active,
  });

  final String userId;
  final String displayName;
  final String bio;
  final bool active;

  factory PeerFacilitator.fromRow(Map<String, dynamic> r) => PeerFacilitator(
    userId: r['user_id'] as String,
    displayName: r['display_name'] as String? ?? 'Peer Facilitator',
    bio: r['bio'] as String? ?? '',
    active: r['active'] as bool? ?? true,
  );
}

class PeerThread {
  const PeerThread({
    required this.id,
    required this.studentId,
    required this.peerId,
    required this.studentName,
    required this.peerName,
    required this.lastMessageAt,
  });

  final String id;
  final String studentId;
  final String peerId;
  final String studentName;
  final String peerName;
  final DateTime lastMessageAt;

  factory PeerThread.fromRow(Map<String, dynamic> r) => PeerThread(
    id: r['id'] as String,
    studentId: r['student_id'] as String,
    peerId: r['peer_id'] as String,
    studentName: r['student_name'] as String? ?? 'Student',
    peerName: r['peer_name'] as String? ?? 'Peer Facilitator',
    lastMessageAt: _date(r['last_message_at'] ?? r['created_at']),
  );
}

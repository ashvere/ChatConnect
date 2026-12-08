/// Where the crisis signal came from in Kai chat.
enum CrisisSource {
  /// kai-backend's hardcoded keyword filter. Hard signal: the student was
  /// shown the SOS overlay.
  keyword,

  /// Gemini's own is_crisis judgment. Softer signal.
  ai,

  /// A Peer Facilitator is worried about the student.
  peer;

  String get label => switch (this) {
    CrisisSource.keyword => 'Crisis keyword · SOS shown',
    CrisisSource.ai => 'Kai flagged possible crisis',
    CrisisSource.peer => 'Peer Facilitator is worried',
  };

  /// Hard signals: shown first, and the alert sound repeats until someone
  /// takes them.
  bool get isUrgent => this != CrisisSource.ai;
}

enum CrisisAlertStatus { newAlert, acknowledged, contacted, resolved }

extension CrisisAlertStatusX on CrisisAlertStatus {
  /// Value stored in the database (`new` is a Dart keyword, hence newAlert).
  String get dbValue => this == CrisisAlertStatus.newAlert ? 'new' : name;

  String get label => switch (this) {
    CrisisAlertStatus.newAlert => 'New',
    CrisisAlertStatus.acknowledged => 'Acknowledged',
    CrisisAlertStatus.contacted => 'Student contacted',
    CrisisAlertStatus.resolved => 'Resolved',
  };

  static CrisisAlertStatus fromDb(String value) => value == 'new'
      ? CrisisAlertStatus.newAlert
      : CrisisAlertStatus.values.byName(value);
}

enum ContactMethod {
  call('call', 'Call'),
  sms('sms', 'SMS'),
  inPerson('in_person', 'In person'),
  chat('chat', 'Chat');

  const ContactMethod(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ContactMethod? fromDb(Object? value) {
    for (final m in values) {
      if (m.dbValue == value) return m;
    }
    return null;
  }
}

class CrisisAlert {
  const CrisisAlert({
    required this.id,
    required this.studentId,
    required this.source,
    required this.status,
    required this.createdAt,
    this.excerpt,
    this.counselorNote,
    this.handledBy,
    this.contactMethod,
    this.contactedAt,
    this.resolutionNote,
  });

  final String id;
  final String studentId;
  final CrisisSource source;
  final CrisisAlertStatus status;
  final DateTime createdAt;

  /// The student's message that triggered the alert (trimmed).
  final String? excerpt;
  final String? counselorNote;

  /// The counselor who took this alert, or null if nobody has yet.
  final String? handledBy;

  /// The latest contact attempt, and when it was logged.
  final ContactMethod? contactMethod;
  final DateTime? contactedAt;

  /// How it ended. Always there once resolved.
  final String? resolutionNote;

  bool get isOpen => status != CrisisAlertStatus.resolved;

  factory CrisisAlert.fromRow(Map<String, dynamic> row) {
    return CrisisAlert(
      id: row['id'] as String,
      studentId: row['student_id'] as String,
      source: CrisisSource.values.byName(row['source'] as String),
      status: CrisisAlertStatusX.fromDb(row['status'] as String),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      excerpt: row['excerpt'] as String?,
      counselorNote: row['counselor_note'] as String?,
      handledBy: row['handled_by'] as String?,
      contactMethod: ContactMethod.fromDb(row['contact_method']),
      contactedAt: row['contacted_at'] == null
          ? null
          : DateTime.parse(row['contacted_at'] as String).toLocal(),
      resolutionNote: row['resolution_note'] as String?,
    );
  }
}

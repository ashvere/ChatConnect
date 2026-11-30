import 'dart:convert';

enum AppointmentType { academic, personal, crisis }

/// `cancelled` = a confirmed session the Guidance Office called off.
enum AppointmentStatus { pending, confirmed, declined, cancelled }

/// How a confirmed session turned out. Set by the counselor afterwards.
enum AppointmentOutcome {
  completed('completed', 'Completed'),
  noShow('no_show', 'No-show'),
  followUp('follow_up', 'Follow-up needed');

  const AppointmentOutcome(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AppointmentOutcome? fromDb(Object? value) {
    for (final o in values) {
      if (o.dbValue == value) return o;
    }
    return null;
  }
}

/// Where a session happens. Chosen by the counselor when accepting.
enum SessionMode {
  video('video', 'Video call'),
  inPerson('in_person', 'In person'),
  chat('chat', 'Chat');

  const SessionMode(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static SessionMode? fromDb(Object? value) {
    for (final m in values) {
      if (m.dbValue == value) return m;
    }
    return null;
  }
}

extension AppointmentTypeLabel on AppointmentType {
  String get label => switch (this) {
    AppointmentType.academic => 'Academic',
    AppointmentType.personal => 'Personal',
    AppointmentType.crisis => 'Crisis',
  };
}

extension AppointmentStatusLabel on AppointmentStatus {
  /// Wording used on the counselor side.
  String get label => switch (this) {
    AppointmentStatus.pending => 'Pending',
    AppointmentStatus.confirmed => 'Accepted',
    AppointmentStatus.declined => 'Rejected',
    AppointmentStatus.cancelled => 'Cancelled',
  };
}

class Appointment {
  const Appointment({
    required this.id,
    required this.userId,
    required this.type,
    required this.subject,
    required this.preferredDate,
    required this.createdAt,
    this.description,
    this.status = AppointmentStatus.pending,
    this.calendarEventLink,
    this.calendarEventId,
    this.meetLink,
    this.counselorNote,
    this.handledBy,
    this.outcome,
    this.mode,
  });

  /// How long a session is booked for.
  static const sessionLength = Duration(minutes: 45);

  final String id;

  /// The student who requested it.
  final String userId;
  final AppointmentType type;
  final String subject;

  /// When the session is (the student's requested time, or the new time if
  /// the counselor rescheduled it).
  final DateTime preferredDate;
  final DateTime createdAt;
  final String? description;
  final AppointmentStatus status;

  /// Set by the counselor app when the appointment is confirmed: the event
  /// on the counselor's Google Calendar and its Meet link.
  final String? calendarEventLink;
  final String? calendarEventId;
  final String? meetLink;

  /// Optional message from the counselor when confirming, declining,
  /// rescheduling or cancelling. Students see it.
  final String? counselorNote;

  /// The counselor who confirmed or declined it.
  final String? handledBy;
  final AppointmentOutcome? outcome;

  /// Null before it's accepted, and on sessions from before this was asked
  /// (those were all video calls).
  final SessionMode? mode;

  /// True until the session's 45 minutes are over.
  bool isUpcoming(DateTime now) =>
      preferredDate.add(sessionLength).isAfter(now);

  /// The Google Calendar event id: stored directly for new bookings, or
  /// read from the event link (`...event?eid=<base64 "id calendar">`) for
  /// bookings made before the id was stored.
  String? get googleEventId {
    if (calendarEventId != null && calendarEventId!.isNotEmpty) {
      return calendarEventId;
    }
    final link = calendarEventLink;
    if (link == null) return null;
    final eid = Uri.tryParse(link)?.queryParameters['eid'];
    if (eid == null || eid.isEmpty) return null;
    try {
      final decoded = utf8.decode(base64Url.decode(base64Url.normalize(eid)));
      final id = decoded.split(' ').first.trim();
      return id.isEmpty ? null : id;
    } catch (_) {
      return null;
    }
  }

  factory Appointment.fromRow(Map<String, dynamic> row) {
    final status = row['status'] as String;
    return Appointment(
      id: row['id'] as String,
      userId: row['student_id'] as String,
      type: AppointmentType.values.byName(row['type'] as String),
      subject: row['subject'] as String,
      description: row['description'] as String?,
      preferredDate: DateTime.parse(row['preferred_at'] as String).toLocal(),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      // Unknown values (e.g. from a newer app version) read as pending
      // rather than crashing the list.
      status:
          AppointmentStatus.values.asNameMap()[status] ??
          AppointmentStatus.pending,
      calendarEventLink: row['calendar_event_link'] as String?,
      calendarEventId: row['calendar_event_id'] as String?,
      meetLink: row['meet_link'] as String?,
      counselorNote: row['counselor_note'] as String?,
      handledBy: row['handled_by'] as String?,
      outcome: AppointmentOutcome.fromDb(row['outcome']),
      mode: SessionMode.fromDb(row['session_mode']),
    );
  }

  Appointment copyWith({
    AppointmentStatus? status,
    DateTime? preferredDate,
    String? counselorNote,
    String? meetLink,
    String? calendarEventLink,
    String? calendarEventId,
    String? handledBy,
    AppointmentOutcome? outcome,
    SessionMode? mode,
  }) {
    return Appointment(
      id: id,
      userId: userId,
      type: type,
      subject: subject,
      preferredDate: preferredDate ?? this.preferredDate,
      createdAt: createdAt,
      description: description,
      status: status ?? this.status,
      calendarEventLink: calendarEventLink ?? this.calendarEventLink,
      calendarEventId: calendarEventId ?? this.calendarEventId,
      meetLink: meetLink ?? this.meetLink,
      counselorNote: counselorNote ?? this.counselorNote,
      handledBy: handledBy ?? this.handledBy,
      outcome: outcome ?? this.outcome,
      mode: mode ?? this.mode,
    );
  }
}

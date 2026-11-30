import '../models/appointment.dart';
import '../models/crisis_alert.dart';
import '../models/office.dart';

/// Totals for the Reports page. Holds counts only, never who.
class OfficeReport {
  const OfficeReport({
    required this.byType,
    required this.byStatus,
    required this.byOutcome,
    required this.byMonth,
    required this.alertsBySource,
    required this.alertsTotal,
    required this.alertsUnanswered,
    required this.medianResponse,
    required this.sessionsHeld,
    required this.interventions,
    required this.byIssue,
  });

  final Map<AppointmentType, int> byType;
  final Map<AppointmentStatus, int> byStatus;
  final Map<AppointmentOutcome, int> byOutcome;

  /// First day of each month → (appointment requests, crisis alerts).
  final Map<DateTime, (int, int)> byMonth;
  final Map<CrisisSource, int> alertsBySource;
  final int alertsTotal;

  /// Alerts nobody has acted on yet.
  final int alertsUnanswered;

  /// Median time from an alert to a counselor's first action on it.
  final Duration? medianResponse;

  /// Sessions marked Completed or Follow-up needed.
  final int sessionsHeld;

  /// Alerts where a counselor contacted the student or resolved it.
  final int interventions;

  /// Issue tag → sessions with that tag, most common first.
  final Map<String, int> byIssue;

  int get appointmentsTotal => byType.values.fold(0, (a, b) => a + b);

  factory OfficeReport.from({
    required List<Appointment> appointments,
    required List<CrisisAlert> alerts,
    required List<AlertEvent> events,
    List<Appointment> sessions = const [],
    Set<String> Function(String appointmentId)? tagsOf,
    required DateTime from,
    required DateTime to,
  }) {
    DateTime month(DateTime d) => DateTime(d.year, d.month);
    final byMonth = <DateTime, (int, int)>{};
    for (
      var m = month(from);
      m.isBefore(to);
      m = DateTime(m.year, m.month + 1)
    ) {
      byMonth[m] = (0, 0);
    }

    final byType = {for (final t in AppointmentType.values) t: 0};
    final byStatus = {for (final s in AppointmentStatus.values) s: 0};
    final byOutcome = {for (final o in AppointmentOutcome.values) o: 0};
    for (final a in appointments) {
      byType[a.type] = byType[a.type]! + 1;
      byStatus[a.status] = byStatus[a.status]! + 1;
      final o = a.outcome;
      if (o != null) byOutcome[o] = byOutcome[o]! + 1;
      final m = month(a.createdAt);
      final c = byMonth[m] ?? (0, 0);
      byMonth[m] = (c.$1 + 1, c.$2);
    }

    final firstAction = <String, DateTime>{};
    for (final e in events) {
      if (e.status == 'new') continue;
      final seen = firstAction[e.alertId];
      if (seen == null || e.createdAt.isBefore(seen)) {
        firstAction[e.alertId] = e.createdAt;
      }
    }
    final bySource = {for (final s in CrisisSource.values) s: 0};
    final waits = <Duration>[];
    var unanswered = 0;
    for (final a in alerts) {
      bySource[a.source] = bySource[a.source]! + 1;
      final m = month(a.createdAt);
      final c = byMonth[m] ?? (0, 0);
      byMonth[m] = (c.$1, c.$2 + 1);
      final first = firstAction[a.id];
      if (first != null) {
        final wait = first.difference(a.createdAt);
        waits.add(wait.isNegative ? Duration.zero : wait);
      } else if (a.status == CrisisAlertStatus.newAlert) {
        unanswered++;
      }
    }
    waits.sort();
    final mid = waits.length ~/ 2;
    final held = sessions.where(
      (a) =>
          a.outcome == AppointmentOutcome.completed ||
          a.outcome == AppointmentOutcome.followUp,
    );
    final issues = <String, int>{};
    for (final a in sessions) {
      for (final t in tagsOf?.call(a.id) ?? const <String>{}) {
        issues[t] = (issues[t] ?? 0) + 1;
      }
    }
    final sortedIssues = issues.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return OfficeReport(
      sessionsHeld: held.length,
      interventions: alerts
          .where(
            (a) =>
                a.status == CrisisAlertStatus.contacted ||
                a.status == CrisisAlertStatus.resolved,
          )
          .length,
      byIssue: Map.fromEntries(sortedIssues),
      byType: byType,
      byStatus: byStatus,
      byOutcome: byOutcome,
      byMonth: byMonth,
      alertsBySource: bySource,
      alertsTotal: alerts.length,
      alertsUnanswered: unanswered,
      medianResponse: waits.isEmpty
          ? null
          : waits.length.isOdd
          ? waits[mid]
          : (waits[mid - 1] + waits[mid]) ~/ 2,
    );
  }
}

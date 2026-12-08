import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/appointment.dart';
import '../../models/crisis_alert.dart';
import '../../services/auth_service.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import '../../widgets/gradient_background.dart';
import 'alert_card.dart';
import 'counselor_widgets.dart';
import 'handoff_card.dart';

/// Counselor home: crisis alerts and appointment requests, live.
class CounselorInboxScreen extends StatefulWidget {
  const CounselorInboxScreen({super.key});

  @override
  State<CounselorInboxScreen> createState() => _CounselorInboxScreenState();
}

/// Which appointments the list shows.
enum _ApptFilter { pending, accepted, rejected, cancelled }

enum _InboxTab { alerts, appointments, humans }

class _CounselorInboxScreenState extends State<CounselorInboxScreen> {
  _InboxTab _tab = _InboxTab.alerts;
  bool _showClosed = false;
  _ApptFilter _apptFilter = _ApptFilter.pending;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final me = context.watch<AuthService>().currentUser;

    final office = context.watch<OfficeService>();
    final handoffs = office.activeHandoffs;

    final alerts = _showClosed
        ? service.alerts.toList()
        : service.alerts.where((a) => a.isOpen).toList();
    // Most urgent first: keyword (SOS) alerts, then newest.
    alerts.sort((a, b) {
      final rank = _alertRank(a).compareTo(_alertRank(b));
      return rank != 0 ? rank : b.createdAt.compareTo(a.createdAt);
    });

    // Separate lists: Pending (waiting for a decision), Accepted
    // (confirmed, upcoming and past), Rejected and Cancelled.
    final now = DateTime.now();
    bool isUpcoming(Appointment a) => a.isUpcoming(now);
    final pending = service.appointments
        .where((a) => a.status == AppointmentStatus.pending)
        .toList();
    final accepted = service.appointments
        .where((a) => a.status == AppointmentStatus.confirmed)
        .toList();
    final rejected = service.appointments
        .where((a) => a.status == AppointmentStatus.declined)
        .toList();
    final cancelled = service.appointments
        .where((a) => a.status == AppointmentStatus.cancelled)
        .toList();
    final appointments = switch (_apptFilter) {
      _ApptFilter.pending => pending,
      _ApptFilter.accepted => accepted,
      _ApptFilter.rejected => rejected,
      _ApptFilter.cancelled => cancelled,
    };
    if (_apptFilter == _ApptFilter.pending) {
      // Crisis-type requests first, then soonest preferred date.
      appointments.sort((a, b) {
        final ac = a.type == AppointmentType.crisis ? 0 : 1;
        final bc = b.type == AppointmentType.crisis ? 0 : 1;
        if (ac != bc) return ac - bc;
        return a.preferredDate.compareTo(b.preferredDate);
      });
    } else {
      // Upcoming sessions first (soonest first), then past ones (most
      // recent first).
      appointments.sort((a, b) {
        final au = isUpcoming(a), bu = isUpcoming(b);
        if (au != bu) return au ? -1 : 1;
        return au
            ? a.preferredDate.compareTo(b.preferredDate)
            : b.preferredDate.compareTo(a.preferredDate);
      });
    }

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Guidance Office',
                          style: textTheme.labelMedium?.copyWith(
                            color: AppColors.primary,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Text(
                          'Hi, ${me?.fullName.isNotEmpty == true ? me!.fullName : 'Counselor'}',
                          style: textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      value: service.newAlertCount,
                      label: 'New crisis alerts',
                      color: AppColors.clayPeach,
                      icon: PhosphorIconsFill.warningCircle,
                      iconColor: AppColors.error,
                      onTap: () => setState(() => _tab = _InboxTab.alerts),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatTile(
                      value: service.pendingAppointmentCount,
                      label: 'Pending requests',
                      color: AppColors.claySky,
                      icon: PhosphorIconsFill.calendarDots,
                      iconColor: AppColors.primary,
                      onTap: () => setState(() {
                        _tab = _InboxTab.appointments;
                        _apptFilter = _ApptFilter.pending;
                      }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatTile(
                      value: office.openHandoffCount,
                      label: 'Asking for a human',
                      color: AppColors.clayMint,
                      icon: PhosphorIconsFill.userSwitch,
                      iconColor: AppColors.clayMintInk,
                      onTap: () => setState(() => _tab = _InboxTab.humans),
                    ),
                  ),
                ],
              ),
              if ((service.error ?? office.error) != null) ...[
                const SizedBox(height: 12),
                Text(
                  (service.error ?? office.error)!,
                  style: textTheme.bodyMedium?.copyWith(color: AppColors.error),
                ),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  GlassChip(
                    label: 'Crisis alerts (${service.openAlerts.length})',
                    icon: PhosphorIconsFill.warningCircle,
                    selected: _tab == _InboxTab.alerts,
                    onTap: () => setState(() => _tab = _InboxTab.alerts),
                  ),
                  GlassChip(
                    label: 'Talk to a human (${office.openHandoffCount})',
                    icon: PhosphorIconsFill.userSwitch,
                    selected: _tab == _InboxTab.humans,
                    onTap: () => setState(() => _tab = _InboxTab.humans),
                  ),
                  GlassChip(
                    label: 'Appointments (${service.pendingAppointmentCount})',
                    icon: PhosphorIconsFill.calendarDots,
                    selected: _tab == _InboxTab.appointments,
                    onTap: () => setState(() => _tab = _InboxTab.appointments),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_tab == _InboxTab.alerts)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    'Show resolved alerts',
                    style: textTheme.bodyMedium,
                  ),
                  value: _showClosed,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setState(() => _showClosed = v),
                )
              else if (_tab == _InboxTab.appointments)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      GlassChip(
                        label: 'Pending (${pending.length})',
                        icon: PhosphorIconsFill.hourglassMedium,
                        selected: _apptFilter == _ApptFilter.pending,
                        onTap: () =>
                            setState(() => _apptFilter = _ApptFilter.pending),
                      ),
                      GlassChip(
                        label: 'Accepted (${accepted.length})',
                        icon: PhosphorIconsFill.checkCircle,
                        selected: _apptFilter == _ApptFilter.accepted,
                        onTap: () =>
                            setState(() => _apptFilter = _ApptFilter.accepted),
                      ),
                      GlassChip(
                        label: 'Rejected (${rejected.length})',
                        icon: PhosphorIconsFill.xCircle,
                        selected: _apptFilter == _ApptFilter.rejected,
                        onTap: () =>
                            setState(() => _apptFilter = _ApptFilter.rejected),
                      ),
                      GlassChip(
                        label: 'Cancelled (${cancelled.length})',
                        icon: PhosphorIconsFill.calendarX,
                        selected: _apptFilter == _ApptFilter.cancelled,
                        onTap: () =>
                            setState(() => _apptFilter = _ApptFilter.cancelled),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              if (_tab == _InboxTab.alerts) ...[
                if (alerts.isEmpty)
                  const CounselorEmptyCard(text: 'No open crisis alerts.'),
                for (final a in alerts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: CrisisAlertTile(alert: a),
                  ),
              ] else if (_tab == _InboxTab.humans) ...[
                if (handoffs.isEmpty)
                  const CounselorEmptyCard(
                    text: 'No students are asking for a human right now.',
                  ),
                for (final h in handoffs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: HandoffCard(request: h),
                  ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    switch (_apptFilter) {
                      _ApptFilter.pending => 'Pending requests',
                      _ApptFilter.accepted => 'Accepted appointments',
                      _ApptFilter.rejected => 'Rejected requests',
                      _ApptFilter.cancelled => 'Cancelled sessions',
                    },
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (appointments.isEmpty)
                  CounselorEmptyCard(
                    text: switch (_apptFilter) {
                      _ApptFilter.pending => 'No pending requests.',
                      _ApptFilter.accepted => 'No accepted appointments yet.',
                      _ApptFilter.rejected => 'No rejected requests.',
                      _ApptFilter.cancelled => 'No cancelled sessions.',
                    },
                  ),
                for (final a in appointments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: CounselorAppointmentCard(appointment: a),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  int _alertRank(CrisisAlert a) {
    if (!a.isOpen) return 3;
    if (a.status == CrisisAlertStatus.newAlert) {
      return a.source.isUrgent ? 0 : 1;
    }
    return 2;
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  final VoidCallback onTap;

  final int value;
  final String label;
  final Color color;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      color: color,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: iconColor),
              const SizedBox(height: 8),
              Text(
                '$value',
                style: textTheme.headlineLarge?.copyWith(fontSize: 28),
              ),
              Text(label, style: textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }
}

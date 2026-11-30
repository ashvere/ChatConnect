import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/crisis_alert.dart';
import '../../models/office.dart';
import '../../services/auth_service.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import 'counselor_widgets.dart';
import 'time_ago.dart';

/// One crisis alert: who raised it, who is handling it, and its actions.
class CrisisAlertTile extends StatelessWidget {
  const CrisisAlertTile({
    super.key,
    required this.alert,
    this.showProfileLink = true,
  });

  final CrisisAlert alert;
  final bool showProfileLink;

  Future<void> _claim(BuildContext context, {bool takeOver = false}) async {
    final service = context.read<CounselorService>();
    final messenger = ScaffoldMessenger.of(context);
    if (takeOver) {
      final yes = await confirmDialog(
        context,
        title: 'Take over this alert?',
        text:
            '${service.personName(alert.handledBy)} is handling it. Talk to '
            'them first if you can.',
        confirmLabel: 'Take over',
      );
      if (!yes || !context.mounted) return;
    }
    await runCounselorAction(context, () async {
      final got = await service.claimAlert(alert.id, takeOver: takeOver);
      if (!got) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Another counselor just took this alert.'),
          ),
        );
      }
    });
  }

  Future<void> _update(
    BuildContext context,
    CrisisAlertStatus status, {
    required String title,
    required String confirmLabel,
    String hint = 'Optional note for the record',
  }) async {
    final service = context.read<CounselorService>();
    final note = await askNote(
      context,
      title: title,
      confirmLabel: confirmLabel,
      hint: hint,
    );
    if (note == null || !context.mounted) return;
    await runCounselorAction(
      context,
      () => service.updateAlert(alert.id, status, note: note),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final me = context.watch<AuthService>().currentUser?.id;
    final urgent = alert.source.isUrgent;
    final student = service.student(alert.studentId);
    final owner = alert.handledBy;
    final mine = owner != null && owner == me;

    return GlassCard(
      color: alert.isOpen
          ? (urgent ? AppColors.clayPeach : AppColors.clayButter)
          : AppColors.claySurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(switch (alert.source) {
                CrisisSource.keyword => PhosphorIconsFill.siren,
                CrisisSource.ai => PhosphorIconsFill.warningCircle,
                CrisisSource.peer => PhosphorIconsFill.usersThree,
              }, color: urgent ? AppColors.error : AppColors.tertiary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  alert.source.label,
                  style: textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: urgent ? AppColors.error : AppColors.tertiary,
                  ),
                ),
              ),
              Text(timeAgo(alert.createdAt), style: textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            service.studentName(alert.studentId),
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (student != null &&
              (student.studentId.isNotEmpty || student.email.isNotEmpty))
            Text(
              [
                student.studentId,
                student.email,
              ].where((s) => s.isNotEmpty).join(' · '),
              style: textTheme.labelMedium,
            ),
          if (alert.excerpt != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                alert.source == CrisisSource.peer
                    ? 'Peer\'s note: ${alert.excerpt}'
                    : '"${alert.excerpt}"',
                style: textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: AppColors.onSurface,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              CounselorStatusPill(label: alert.status.label),
              CounselorStatusPill(
                label: owner == null
                    ? 'Nobody has taken this yet'
                    : mine
                    ? 'You are handling this'
                    : 'Handled by ${service.personName(owner)}',
              ),
            ],
          ),
          if (alert.counselorNote != null) ...[
            const SizedBox(height: 6),
            Text('Note: ${alert.counselorNote}', style: textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (alert.isOpen && owner == null)
                CounselorActionButton(
                  icon: PhosphorIconsBold.handPalm,
                  label: 'I\'ll handle this',
                  primary: true,
                  onTap: () => _claim(context),
                ),
              CounselorActionButton(
                icon: PhosphorIconsFill.chatCircle,
                label: 'Message',
                primary: !(alert.isOpen && owner == null),
                onTap: () => openStudentChat(context, alert.studentId),
              ),
              if (alert.isOpen && alert.status != CrisisAlertStatus.contacted)
                CounselorActionButton(
                  icon: PhosphorIconsFill.phoneCall,
                  label: 'Contacted',
                  onTap: () => _update(
                    context,
                    CrisisAlertStatus.contacted,
                    title: 'Student contacted',
                    confirmLabel: 'Save',
                    hint: 'How did you reach them? (optional)',
                  ),
                ),
              if (alert.isOpen)
                CounselorActionButton(
                  icon: PhosphorIconsFill.checkCircle,
                  label: 'Resolve',
                  onTap: () => _update(
                    context,
                    CrisisAlertStatus.resolved,
                    title: 'Resolve alert',
                    confirmLabel: 'Resolve',
                  ),
                ),
              if (alert.isOpen && owner != null && !mine)
                CounselorActionButton(
                  icon: PhosphorIconsBold.arrowsLeftRight,
                  label: 'Take over',
                  onTap: () => _claim(context, takeOver: true),
                ),
              CounselorActionButton(
                icon: PhosphorIconsBold.clockCounterClockwise,
                label: 'History',
                onTap: () => showAlertHistory(context, alert),
              ),
              if (showProfileLink)
                CounselorActionButton(
                  icon: PhosphorIconsFill.user,
                  label: 'Profile',
                  onTap: () =>
                      context.go('/counselor/students/${alert.studentId}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showAlertHistory(BuildContext context, CrisisAlert alert) {
  final service = context.read<CounselorService>();
  final future = context.read<OfficeService>().alertEvents(alert.id).then((e) {
    service.ensureProfiles([for (final x in e) ?x.actorId]);
    return e;
  });
  final format = DateFormat('MMM d, h:mm a');
  return showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Alert history'),
      content: SizedBox(
        width: 420,
        child: FutureBuilder<List<AlertEvent>>(
          future: future,
          builder: (context, snap) {
            if (snap.hasError) {
              return const Text("Couldn't load the history. Try again.");
            }
            if (!snap.hasData) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return ListenableBuilder(
              listenable: service,
              builder: (context, _) => SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in snap.data!)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${CrisisAlertStatusX.fromDb(e.status).label} · '
                          '${service.personName(e.actorId)}',
                        ),
                        subtitle: Text(
                          [format.format(e.createdAt), ?e.note].join('\n'),
                        ),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Alert raised'),
                      subtitle: Text(format.format(alert.createdAt)),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

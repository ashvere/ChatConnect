import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/counselor_lists.dart';
import '../../models/appointment.dart';
import '../../services/auth_service.dart';
import '../../services/counselor_chat_repository.dart';
import '../../services/counselor_service.dart';
import '../../services/meet_scheduler.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';
import 'appointment_actions.dart';
import 'time_ago.dart';

// Pieces shared by the counselor pages: the appointment card and its
// actions, pills, buttons and small dialogs.

/// Opens (or creates) the student's chat thread and navigates to it.
Future<void> openStudentChat(BuildContext context, String studentId) async {
  final repo = context.read<CounselorChatRepository>();
  final router = GoRouter.of(context);
  final messenger = ScaffoldMessenger.of(context);
  try {
    final threadId = await repo.threadIdForStudent(studentId);
    router.go('/counselor/chats/$threadId?student=$studentId');
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't open the chat. Try again.")),
    );
  }
}

/// Asks for an optional note before a status change. Returns null if
/// cancelled, or the (possibly empty) note.
Future<String?> askNote(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String hint = 'Optional note for the record',
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        maxLines: 3,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(confirmLabel),
        ),
      ],
    ),
  ).whenComplete(controller.dispose);
}

/// Green confirmation that an action went through.
void showDone(ScaffoldMessengerState messenger, String text) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      backgroundColor: AppColors.verified,
      content: Row(
        children: [
          const Icon(PhosphorIconsFill.checkCircle, color: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    ),
  );

/// Runs [action], then shows [done] (if given), or that it failed.
Future<void> runCounselorAction(
  BuildContext context,
  Future<void> Function() action, {
  String? done,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    if (done != null) showDone(messenger, done);
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't save that change. Try again.")),
    );
  }
}

Future<void> openCounselorLink(BuildContext context, String url) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not open the link.')),
    );
  }
}

/// Yes/no question. False when dismissed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String text,
  required String confirmLabel,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ) ??
    false;

/// Date then time, from today onwards. Null if either is dismissed.
Future<DateTime?> pickDateTime(
  BuildContext context, {
  DateTime? initial,
  String? help,
}) async {
  final today = DateUtils.dateOnly(DateTime.now());
  final first = initial ?? DateTime.now();
  final date = await showDatePicker(
    context: context,
    helpText: help,
    initialDate: first.isBefore(today) ? today : first,
    firstDate: today,
    lastDate: today.add(const Duration(days: 365)),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    helpText: help,
    initialTime: TimeOfDay.fromDateTime(first),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Title, subtitle and a scrolling body: every counselor page.
class CounselorPage extends StatelessWidget {
  const CounselorPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.onBack,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (onBack != null)
                      IconButton(
                        tooltip: 'Back',
                        onPressed: onBack,
                        icon: const Icon(PhosphorIconsBold.arrowLeft),
                      ),
                    Expanded(
                      child: Text(title, style: textTheme.headlineMedium),
                    ),
                  ],
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: textTheme.bodyMedium),
                ],
                const SizedBox(height: 20),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CounselorAppointmentCard extends StatelessWidget {
  const CounselorAppointmentCard({
    super.key,
    required this.appointment,
    this.showProfileLink = true,
  });

  final Appointment appointment;
  final bool showProfileLink;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final office = context.watch<OfficeService>();
    final a = appointment;
    final isCrisis = a.type == AppointmentType.crisis;
    final when = DateFormat('EEE, MMM d · h:mm a').format(a.preferredDate);
    final me = context.watch<AuthService>().currentUser?.id;
    final mine = a.handledBy == null || a.handledBy == me;
    final confirmed = a.status == AppointmentStatus.confirmed;
    final now = DateTime.now();
    final upcoming = a.isUpcoming(now);
    final started = !a.preferredDate.isAfter(now);

    return GlassCard(
      color: isCrisis && a.status == AppointmentStatus.pending
          ? AppColors.clayPeach
          : AppColors.claySurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppointmentTypePill(type: a.type),
              const Spacer(),
              Text(
                'Requested ${timeAgo(a.createdAt)}',
                style: textTheme.labelMedium,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            a.subject,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(service.studentName(a.userId), style: textTheme.bodyMedium),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                PhosphorIconsFill.clock,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                when,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSurface,
                ),
              ),
            ],
          ),
          if (a.description != null && a.description!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(a.description!, style: textTheme.bodyMedium),
          ],
          if (a.meetLink != null &&
              a.status == AppointmentStatus.confirmed) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                CounselorActionButton(
                  icon: PhosphorIconsFill.videoCamera,
                  label: 'Join Google Meet',
                  primary: true,
                  onTap: () => openCounselorLink(context, a.meetLink!),
                ),
                if (a.calendarEventLink != null)
                  CounselorActionButton(
                    icon: PhosphorIconsFill.calendarBlank,
                    label: 'Open in Calendar',
                    onTap: () =>
                        openCounselorLink(context, a.calendarEventLink!),
                  ),
                if (a.meetLink == DemoMeetScheduler.demoMeetLink)
                  Text(
                    'Demo link (Google not connected yet)',
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.outline,
                    ),
                  ),
              ],
            ),
          ],
          if (a.status != AppointmentStatus.pending) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                CounselorStatusPill(label: a.status.label),
                if (a.mode != null) CounselorStatusPill(label: a.mode!.label),
                if (a.outcome != null)
                  CounselorStatusPill(label: a.outcome!.label),
                if (a.handledBy != null)
                  CounselorStatusPill(
                    label: a.handledBy == me
                        ? 'Handled by you'
                        : 'Handled by ${service.personName(a.handledBy)}',
                  ),
              ],
            ),
          ],
          if (a.counselorNote != null) ...[
            const SizedBox(height: 6),
            Text('Note: ${a.counselorNote}', style: textTheme.bodyMedium),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (a.status == AppointmentStatus.pending) ...[
                CounselorActionButton(
                  icon: PhosphorIconsBold.check,
                  label: 'Accept',
                  primary: true,
                  onTap: () => confirmAppointment(context, a),
                ),
                CounselorActionButton(
                  icon: PhosphorIconsFill.calendarPlus,
                  label: 'Reschedule',
                  onTap: () => confirmAppointment(context, a, newTime: true),
                ),
                CounselorActionButton(
                  icon: PhosphorIconsBold.x,
                  label: 'Decline',
                  onTap: () async {
                    final note = await askNote(
                      context,
                      title: 'Decline appointment',
                      confirmLabel: 'Decline',
                      hint: 'Reason or a better time (shown to the student)',
                    );
                    if (note == null || !context.mounted) return;
                    await runCounselorAction(
                      context,
                      () => service.decideAppointment(
                        a.id,
                        AppointmentStatus.declined,
                        note: note,
                      ),
                      done: 'Request declined',
                    );
                  },
                ),
              ],
              // Only the counselor whose calendar holds the event can move it.
              if (confirmed && upcoming && mine)
                CounselorActionButton(
                  icon: PhosphorIconsFill.calendarPlus,
                  label: 'Reschedule',
                  onTap: () => rescheduleAppointment(context, a),
                ),
              if (confirmed && upcoming)
                CounselorActionButton(
                  icon: PhosphorIconsBold.x,
                  label: 'Cancel session',
                  onTap: () => cancelAppointment(context, a),
                ),
              CounselorActionButton(
                icon: PhosphorIconsFill.chatCircle,
                label: 'Message',
                onTap: () => openStudentChat(context, a.userId),
              ),
              if (showProfileLink)
                CounselorActionButton(
                  icon: PhosphorIconsFill.user,
                  label: 'Profile & notes',
                  onTap: () => context.go('/counselor/students/${a.userId}'),
                ),
            ],
          ),
          if (confirmed) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Issues', style: textTheme.labelMedium),
                for (final t in office.tagsOf(a.id))
                  InputChip(
                    label: Text(t, style: const TextStyle(fontSize: 12)),
                    deleteButtonTooltipMessage: 'Remove',
                    onDeleted: () => runCounselorAction(
                      context,
                      () => office.toggleTag(a.id, t),
                    ),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Add issue tag',
                  icon: const Icon(PhosphorIconsBold.plus, size: 16),
                  onSelected: (t) => runCounselorAction(
                    context,
                    () => office.toggleTag(a.id, t),
                  ),
                  itemBuilder: (_) => [
                    for (final t in issueTags)
                      if (!office.tagsOf(a.id).contains(t))
                        PopupMenuItem(value: t, child: Text(t)),
                  ],
                ),
              ],
            ),
          ],
          if (confirmed && started) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('How did it go?', style: textTheme.labelMedium),
                for (final o in AppointmentOutcome.values)
                  ChoiceChip(
                    label: Text(o.label),
                    selected: a.outcome == o,
                    onSelected: (_) => runCounselorAction(
                      context,
                      () => service.setOutcome(a.id, o),
                      done: 'Marked as ${o.label}',
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class AppointmentTypePill extends StatelessWidget {
  const AppointmentTypePill({super.key, required this.type});

  final AppointmentType type;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (type) {
      AppointmentType.crisis => (AppColors.errorContainer, AppColors.error),
      AppointmentType.personal => (AppColors.clayLavender, AppColors.primary),
      AppointmentType.academic => (AppColors.claySky, AppColors.secondary),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        type.label,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class CounselorStatusPill extends StatelessWidget {
  const CounselorStatusPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class CounselorActionButton extends StatelessWidget {
  const CounselorActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? Colors.white : AppColors.primary;
    return GestureDetector(
      onTap: onTap,
      child: Clay(
        borderRadius: 18,
        depth: 0.5,
        color: primary ? AppColors.primaryContainer : AppColors.claySurface,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CounselorEmptyCard extends StatelessWidget {
  const CounselorEmptyCard({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        children: [
          const Icon(PhosphorIconsFill.sparkle, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../constants/counselor_lists.dart';
import '../../models/appointment.dart';
import '../../models/office.dart';
import '../../models/session_note.dart';
import '../../models/user_profile.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../services/session_notes_repository.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import 'alert_card.dart';
import 'counselor_widgets.dart';

enum _Tab { notes, appointments, alerts, referrals, access }

/// One student's record. Opening it is written to the access log.
///
/// Mood check-ins, journal entries and Kai conversations are not here: the
/// Terms of Care promise students that counselors can't see them.
class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({
    super.key,
    required this.studentId,
    this.showAppointments = false,
  });

  /// Opens on the Appointments tab.
  final bool showAppointments;

  final String studentId;

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  late _Tab _tab = widget.showAppointments ? _Tab.appointments : _Tab.notes;
  late final _Live<SessionNote> _notes;
  late final _Live<Referral> _referrals;
  late final _Live<AccessLogEntry> _access;

  String get _id => widget.studentId;

  @override
  void initState() {
    super.initState();
    final office = context.read<OfficeService>();
    _notes = _Live(context.read<SessionNotesRepository>().watch(_id));
    _referrals = _Live(office.watchReferrals(_id));
    _access = _Live(office.watchAccessLog(_id));
    final service = context.read<CounselorService>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      service.ensureProfiles([_id]);
      office.logAccess(_id, 'Opened student record');
    });
  }

  @override
  void dispose() {
    _notes.dispose();
    _referrals.dispose();
    _access.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<CounselorService>();
    final student = service.student(_id);
    final appointments =
        service.appointments.where((a) => a.userId == _id).toList()
          ..sort((a, b) => b.preferredDate.compareTo(a.preferredDate));
    final alerts = service.alerts.where((a) => a.studentId == _id).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    Widget chip(String label, _Tab tab) => GlassChip(
      label: label,
      selected: _tab == tab,
      onTap: () => setState(() => _tab = tab),
    );

    return CounselorPage(
      title: service.studentName(_id),
      subtitle: [
        student?.studentId ?? '',
        student?.course ?? '',
      ].where((s) => s.isNotEmpty).join(' · '),
      onBack: () => context.go('/counselor/students'),
      children: [
        _DetailsCard(studentId: _id, student: student),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip('Session notes', _Tab.notes),
            chip('Appointments (${appointments.length})', _Tab.appointments),
            chip('Crisis alerts (${alerts.length})', _Tab.alerts),
            chip('Referrals', _Tab.referrals),
            chip('Access log', _Tab.access),
          ],
        ),
        const SizedBox(height: 16),
        switch (_tab) {
          _Tab.notes => _NotesTab(
            studentId: _id,
            stream: _notes,
            appointments: appointments,
          ),
          _Tab.appointments => Column(
            children: [
              if (appointments.isEmpty)
                const CounselorEmptyCard(text: 'No appointments yet.'),
              for (final a in appointments)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: CounselorAppointmentCard(
                    appointment: a,
                    showProfileLink: false,
                  ),
                ),
            ],
          ),
          _Tab.alerts => Column(
            children: [
              if (alerts.isEmpty)
                const CounselorEmptyCard(text: 'No crisis alerts.'),
              for (final a in alerts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: CrisisAlertTile(alert: a, showProfileLink: false),
                ),
            ],
          ),
          _Tab.referrals => _ReferralsTab(studentId: _id, stream: _referrals),
          _Tab.access => _AccessTab(stream: _access),
        },
      ],
    );
  }
}

/// Keeps the latest value of a live list while the page is open, so tabs
/// can be switched without loading again.
class _Live<T> extends ChangeNotifier {
  _Live(Stream<List<T>> stream) {
    _sub = stream.listen(
      (rows) {
        data = rows;
        failed = false;
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Student record list failed: $e');
        failed = true;
        notifyListeners();
      },
    );
  }

  late final StreamSubscription<List<T>> _sub;
  List<T>? data;
  bool failed = false;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.studentId, required this.student});

  final String studentId;
  final UserProfile? student;

  Future<void> _togglePeer(BuildContext context, bool active) async {
    final office = context.read<OfficeService>();
    final name = context.read<CounselorService>().studentName(studentId);
    var bio = office.peer(studentId)?.bio ?? '';
    if (active) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Make $name a Peer Facilitator?'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Their name will appear in the student app and students '
                  'can message them. Only approve students who agreed and '
                  'finished your training. They get no access to alerts, '
                  'appointments or notes.',
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: bio,
                  maxLength: 300,
                  maxLines: 2,
                  onChanged: (v) => bio = v,
                  decoration: const InputDecoration(
                    hintText: 'Short introduction shown to students',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Approve'),
            ),
          ],
        ),
      );
      if (yes != true) return;
    } else {
      final yes = await confirmDialog(
        context,
        title: 'Remove $name as Peer Facilitator?',
        text: 'They lose access to their peer chats right away.',
        confirmLabel: 'Remove',
      );
      if (!yes) return;
    }
    if (!context.mounted) return;
    await runCounselorAction(
      context,
      () => office.setPeer(studentId, active: active, name: name, bio: bio),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final office = context.watch<OfficeService>();
    final assigned = office.assignedTo(studentId);
    final isPeer = office.peer(studentId)?.active ?? false;
    final s = student;
    // Someone assigned who is no longer in the list still needs an entry.
    final known = office.counselors.any((c) => c.id == assigned);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (office.deletionRequests[studentId] case final asked?) ...[
            Text(
              'Asked for their account to be deleted on '
              '${DateFormat('MMM d, y').format(asked)}. Resolve any open '
              'alert, then ask the system administrator to delete it.',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.error),
            ),
            const SizedBox(height: 12),
          ],
          if (s != null)
            Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                _Fact(
                  'Email',
                  s.email.toLowerCase().endsWith('@wvsu.edu.ph')
                      ? s.email
                      : '${s.email} (personal, not WVSU)',
                ),
                _Fact('School ID', s.studentId),
                _Fact('Course', s.course),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Year', style: textTheme.labelMedium),
                    DropdownButton<String>(
                      isDense: true,
                      value: yearLevels.contains(office.yearOf(studentId))
                          ? office.yearOf(studentId)
                          : null,
                      hint: const Text('Not set'),
                      items: [
                        for (final y in yearLevels)
                          DropdownMenuItem(value: y, child: Text(y)),
                      ],
                      onChanged: (y) => runCounselorAction(
                        context,
                        () => office.setYear(studentId, y!),
                        done: 'Year saved',
                      ),
                    ),
                  ],
                ),
                _Fact('Gender', s.gender?.label ?? ''),
                _Fact(
                  'Birthday',
                  s.birthday == null
                      ? ''
                      : DateFormat('MMM d, y').format(s.birthday!),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Flags', style: textTheme.labelMedium),
              for (final f in office.flagsOf(studentId))
                InputChip(
                  label: Text(f.label, style: const TextStyle(fontSize: 12)),
                  deleteButtonTooltipMessage: 'Remove flag',
                  onDeleted: () => runCounselorAction(
                    context,
                    () => office.removeFlag(f.id),
                    done: 'Flag removed',
                  ),
                ),
              PopupMenuButton<String>(
                tooltip: 'Add flag',
                icon: const Icon(PhosphorIconsBold.plus, size: 16),
                onSelected: (label) async {
                  var flag = label;
                  if (flag.isEmpty) {
                    flag =
                        (await askNote(
                          context,
                          title: 'New flag',
                          confirmLabel: 'Add',
                          hint: 'Short and non-clinical (60 letters at most)',
                        ))?.trim() ??
                        '';
                    if (flag.isEmpty || !context.mounted) return;
                    if (flag.length > 60) flag = flag.substring(0, 60);
                  }
                  await runCounselorAction(
                    context,
                    () => office.addFlag(studentId, flag),
                    done: 'Flag added',
                  );
                },
                itemBuilder: (_) => [
                  for (final l in suggestedFlags)
                    if (!office.flagsOf(studentId).any((f) => f.label == l))
                      PopupMenuItem(value: l, child: Text(l)),
                  const PopupMenuItem(value: '', child: Text('Other…')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CounselorActionButton(
                icon: PhosphorIconsFill.chatCircle,
                label: 'Message',
                primary: true,
                onTap: () => openStudentChat(context, studentId),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Assigned to', style: textTheme.labelMedium),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: known ? assigned : null,
                    hint: Text(
                      assigned == null
                          ? 'Nobody'
                          : context.read<CounselorService>().personName(
                              assigned,
                            ),
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('Nobody')),
                      for (final c in office.counselors)
                        DropdownMenuItem(value: c.id, child: Text(c.fullName)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      runCounselorAction(
                        context,
                        () => v.isEmpty
                            ? office.unassign(studentId)
                            : office.assign(studentId, v),
                        done: 'Assignment saved',
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('Peer Facilitator', style: textTheme.bodyMedium),
            value: isPeer,
            activeThumbColor: AppColors.primary,
            onChanged: (v) => _togglePeer(context, v),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: textTheme.labelMedium),
        SelectableText(
          value.isEmpty ? 'Not given' : value,
          style: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
        ),
      ],
    );
  }
}

/// Loading, error and empty states around a live list.
class _LiveList<T> extends StatelessWidget {
  const _LiveList({
    required this.stream,
    required this.empty,
    required this.builder,
  });

  final _Live<T> stream;
  final String empty;
  final Widget Function(T item) builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: stream,
    builder: (context, _) {
      final rows = stream.data;
      if (rows == null && stream.failed) {
        return const CounselorEmptyCard(
          text: "Couldn't load this list. Reload the page to try again.",
        );
      }
      if (rows == null) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (rows.isEmpty) return CounselorEmptyCard(text: empty);
      return Column(
        children: [
          for (final item in rows.take(200))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: builder(item),
            ),
        ],
      );
    },
  );
}

class _NotesTab extends StatelessWidget {
  const _NotesTab({
    required this.studentId,
    required this.stream,
    required this.appointments,
  });

  final String studentId;
  final _Live<SessionNote> stream;
  final List<Appointment> appointments;

  Future<void> _write(BuildContext context, {SessionNote? editing}) async {
    final repo = context.read<SessionNotesRepository>();
    final result = await showDialog<(String, String?)>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _NoteDialog(editing: editing, appointments: appointments),
    );
    if (result == null || !context.mounted) return;
    final (body, appointmentId) = result;
    await runCounselorAction(
      context,
      () => editing == null
          ? repo.add(
              studentId: studentId,
              body: body,
              appointmentId: appointmentId,
            )
          : repo.update(editing.id, body),
      done: 'Note saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final repo = context.read<SessionNotesRepository>();
    final format = DateFormat('MMM d, y · h:mm a');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Only counselors can read these. Students never see them.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        CounselorActionButton(
          icon: PhosphorIconsBold.plus,
          label: 'Add note',
          primary: true,
          onTap: () => _write(context),
        ),
        const SizedBox(height: 14),
        _LiveList<SessionNote>(
          stream: stream,
          empty: 'No session notes yet.',
          builder: (n) {
            service.ensureProfiles([n.authorId]);
            Appointment? about;
            for (final a in appointments) {
              if (a.id == n.appointmentId) about = a;
            }
            return GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${service.personName(n.authorId)} · '
                          '${format.format(n.createdAt)}'
                          '${n.wasEdited ? ' · edited' : ''}',
                          style: textTheme.labelMedium,
                        ),
                      ),
                      if (n.authorId == repo.currentUserId) ...[
                        IconButton(
                          tooltip: 'Edit note',
                          icon: const Icon(
                            PhosphorIconsBold.pencilSimple,
                            size: 18,
                          ),
                          onPressed: () => _write(context, editing: n),
                        ),
                        IconButton(
                          tooltip: 'Delete note',
                          icon: const Icon(
                            PhosphorIconsBold.trash,
                            size: 18,
                            color: AppColors.error,
                          ),
                          onPressed: () async {
                            final yes = await confirmDialog(
                              context,
                              title: 'Delete this note?',
                              text: 'This cannot be undone.',
                              confirmLabel: 'Delete',
                            );
                            if (!yes || !context.mounted) return;
                            await runCounselorAction(
                              context,
                              () => repo.delete(n.id),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                  if (about != null)
                    Text(
                      'Session: ${about.subject}',
                      style: textTheme.labelMedium,
                    ),
                  const SizedBox(height: 6),
                  SelectableText(
                    n.body,
                    style: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Returns (body, appointment id), or null if cancelled.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.editing, required this.appointments});

  final SessionNote? editing;
  final List<Appointment> appointments;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _body = TextEditingController(text: widget.editing?.body ?? '');
  String? _appointmentId;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = widget.appointments
        .where((a) => a.status == AppointmentStatus.confirmed)
        .toList();
    return AlertDialog(
      title: Text(widget.editing == null ? 'New session note' : 'Edit note'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _body,
              autofocus: true,
              minLines: 5,
              maxLines: 12,
              maxLength: 20000,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'What happened, what was agreed, what comes next',
                counterText: '',
              ),
            ),
            if (widget.editing == null && sessions.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButton<String>(
                isExpanded: true,
                value: _appointmentId,
                hint: const Text('About a session (optional)'),
                items: [
                  for (final a in sessions)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        '${DateFormat('MMM d').format(a.preferredDate)} · '
                        '${a.subject}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _appointmentId = v),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _body.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, (_body.text, _appointmentId)),
          child: const Text('Save note'),
        ),
      ],
    );
  }
}

class _ReferralsTab extends StatelessWidget {
  const _ReferralsTab({required this.studentId, required this.stream});

  final String studentId;
  final _Live<Referral> stream;

  Future<void> _add(BuildContext context) async {
    final office = context.read<OfficeService>();
    final result = await showDialog<(String?, String?, String)>(
      context: context,
      builder: (_) => _ReferralDialog(
        counselors: office.counselors.where((c) => c.id != office.me).toList(),
      ),
    );
    if (result == null || !context.mounted) return;
    final (toCounselor, toOffice, reason) = result;
    await runCounselorAction(
      context,
      () => office.refer(
        studentId,
        toCounselor: toCounselor,
        toOffice: toOffice,
        reason: reason,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CounselorActionButton(
          icon: PhosphorIconsBold.arrowBendUpRight,
          label: 'Refer student',
          primary: true,
          onTap: () => _add(context),
        ),
        const SizedBox(height: 14),
        _LiveList<Referral>(
          stream: stream,
          empty: 'No referrals yet.',
          builder: (r) {
            service.ensureProfiles([r.fromCounselor, ?r.toCounselor]);
            return GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'To ${r.toOffice ?? service.personName(r.toCounselor)}',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'By ${service.personName(r.fromCounselor)} · '
                    '${DateFormat('MMM d, y').format(r.createdAt)}',
                    style: textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(r.reason, style: textTheme.bodyMedium),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Returns (counselor id, office name, reason); exactly one of the first two.
class _ReferralDialog extends StatefulWidget {
  const _ReferralDialog({required this.counselors});

  final List<UserProfile> counselors;

  @override
  State<_ReferralDialog> createState() => _ReferralDialogState();
}

class _ReferralDialogState extends State<_ReferralDialog> {
  String? _to; // counselor id, or '' for another office
  final _office = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _office.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outside = _to == '';
    final ready =
        _to != null &&
        _reason.text.trim().isNotEmpty &&
        (!outside || _office.text.trim().isNotEmpty);
    return AlertDialog(
      title: const Text('Refer student'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButton<String>(
              isExpanded: true,
              value: _to,
              hint: const Text('Refer to'),
              items: [
                for (final c in widget.counselors)
                  DropdownMenuItem(value: c.id, child: Text(c.fullName)),
                const DropdownMenuItem(
                  value: '',
                  child: Text('Another office or professional'),
                ),
              ],
              onChanged: (v) => setState(() => _to = v),
            ),
            if (outside) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _office,
                maxLength: 200,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Office or professional',
                  counterText: '',
                ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _reason,
              maxLines: 3,
              maxLength: 2000,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Reason',
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              outside
                  ? 'This only records the referral. It does not contact them.'
                  : 'The student will be assigned to this counselor.',
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: ready
              ? () => Navigator.pop(context, (
                  outside ? null : _to,
                  outside ? _office.text.trim() : null,
                  _reason.text,
                ))
              : null,
          child: const Text('Save referral'),
        ),
      ],
    );
  }
}

class _AccessTab extends StatelessWidget {
  const _AccessTab({required this.stream});

  final _Live<AccessLogEntry> stream;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<CounselorService>();
    final format = DateFormat('MMM d, y · h:mm a');
    return _LiveList<AccessLogEntry>(
      stream: stream,
      empty: 'No one has opened this record yet.',
      builder: (e) {
        service.ensureProfiles([e.actorId]);
        return GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text('${service.personName(e.actorId)} · ${e.action}'),
              ),
              Text(
                format.format(e.createdAt),
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        );
      },
    );
  }
}

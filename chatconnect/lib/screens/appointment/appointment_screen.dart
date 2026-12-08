import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../widgets/back_to_home.dart';
import '../../constants/crisis_contacts.dart';
import '../../models/appointment.dart';
import '../../services/appointment_service.dart';
import '../../services/student_support_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';
import 'widgets/join_call_sheet.dart';
import 'widgets/next_session_card.dart';

/// Colour and icon per appointment type, used by the chips and the tiles.
extension _TypeStyle on AppointmentType {
  Color get color => switch (this) {
    AppointmentType.academic => AppColors.claySky,
    AppointmentType.personal => AppColors.clayLavender,
    AppointmentType.crisis => AppColors.clayRose,
  };
  Color get ink => switch (this) {
    AppointmentType.academic => AppColors.claySkyInk,
    AppointmentType.personal => AppColors.clayLavenderInk,
    AppointmentType.crisis => AppColors.clayRoseInk,
  };
  IconData get icon => switch (this) {
    AppointmentType.academic => PhosphorIconsFill.bookOpen,
    AppointmentType.personal => PhosphorIconsFill.heart,
    AppointmentType.crisis => PhosphorIconsFill.warning,
  };
}

class AppointmentScreen extends StatefulWidget {
  const AppointmentScreen({super.key});

  @override
  State<AppointmentScreen> createState() => _AppointmentScreenState();
}

class _AppointmentScreenState extends State<AppointmentScreen> {
  AppointmentType _type = AppointmentType.academic;
  DateTime? _preferredDate;
  TimeOfDay? _preferredTime;
  final _subjectController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _isBooking = false;

  /// Free times on the chosen day; null = any time can be requested.
  List<DateTime>? _slots;
  bool _loadingSlots = false;

  /// Crisis requests are never limited to office hours.
  bool get _useSlots => _slots != null && _type != AppointmentType.crisis;

  @override
  void dispose() {
    _subjectController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate:
          _preferredDate ?? DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _preferredDate = picked;
      _preferredTime = null;
      _slots = null;
      _loadingSlots = true;
    });
    List<DateTime>? slots;
    try {
      slots = await context.read<StudentSupportService>().availableSlots(
        picked,
      );
    } catch (e) {
      // Any time can still be requested; the counselor decides.
      debugPrint('Could not load free times: $e');
    }
    if (!mounted || _preferredDate != picked) return;
    setState(() {
      _slots = slots;
      _loadingSlots = false;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _preferredTime ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) setState(() => _preferredTime = picked);
  }

  void _toast(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _submit() async {
    if (_subjectController.text.trim().isEmpty) {
      return _toast('Please give this appointment a subject.');
    }
    if (_preferredDate == null) {
      return _toast('Please choose a preferred date first.');
    }
    if (_preferredTime == null) {
      return _toast(
        _useSlots && _slots!.isEmpty
            ? 'No free times that day. Please choose another date.'
            : 'Please choose a preferred time first.',
      );
    }
    final preferredDateTime = DateTime(
      _preferredDate!.year,
      _preferredDate!.month,
      _preferredDate!.day,
      _preferredTime!.hour,
      _preferredTime!.minute,
    );
    if (preferredDateTime.isBefore(DateTime.now())) {
      return _toast('Please choose a time later than now.');
    }
    final description = _descriptionController.text.trim();

    setState(() => _isBooking = true);
    try {
      await context.read<AppointmentService>().requestAppointment(
        type: _type,
        subject: _subjectController.text.trim(),
        preferredDate: preferredDateTime,
        description: description.isEmpty ? null : description,
      );
    } catch (e) {
      debugPrint('Appointment request failed: $e');
      if (!mounted) return;
      setState(() => _isBooking = false);
      return _toast(
        "Couldn't send your request to the Guidance Office. Check your "
        'connection and try again.',
      );
    }
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() {
      _isBooking = false;
      _preferredDate = null;
      _preferredTime = null;
      _slots = null;
      _subjectController.clear();
      _descriptionController.clear();
      _type = AppointmentType.academic;
    });
    _toast(
      "Request sent. You'll see your video call link here once a counselor "
      'confirms it.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final appointments = context.watch<AppointmentService>().appointments;
    final now = DateTime.now();

    // Next confirmed video session that hasn't ended yet.
    final next =
        appointments.where((a) => a.isVideoReady && !a.isOver(now)).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final nextSession = next.isEmpty ? null : next.first;

    final upcoming =
        appointments
            .where(
              (a) =>
                  a != nextSession &&
                  a.status != AppointmentStatus.declined &&
                  a.status != AppointmentStatus.cancelled &&
                  !a.isOver(now),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final past =
        appointments
            .where(
              (a) =>
                  a.status == AppointmentStatus.declined ||
                  a.status == AppointmentStatus.cancelled ||
                  a.isOver(now),
            )
            .toList()
          ..sort((a, b) => b.start.compareTo(a.start));

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              _Header(onBack: () => goBackOrHome(context)),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                  children: [
                    if (nextSession != null) ...[
                      NextSessionCard(appointment: nextSession),
                      const SizedBox(height: 24),
                    ],
                    _buildBookingCard(textTheme),
                    if (upcoming.isNotEmpty) ...[
                      const SizedBox(height: 28),
                      _SectionLabel('UPCOMING'),
                      const SizedBox(height: 10),
                      for (final a in upcoming)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _AppointmentTile(appointment: a),
                        ),
                    ],
                    if (past.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _SectionLabel('PAST'),
                      const SizedBox(height: 10),
                      for (final a in past)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _AppointmentTile(appointment: a, past: true),
                        ),
                    ],
                    if (appointments.isEmpty) ...[
                      const SizedBox(height: 20),
                      Center(
                        child: Text(
                          'No appointment requests yet.',
                          style: textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingCard(TextTheme textTheme) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Book a video session', style: textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Talk one-on-one with a real WVSU Guidance Counselor over '
            'Google Meet.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          const _HowItWorks(),
          const SizedBox(height: 20),
          Text('What is it about?', style: textTheme.labelMedium),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final t in AppointmentType.values)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: t == AppointmentType.values.last ? 0 : 8,
                    ),
                    child: _TypeChip(
                      type: t,
                      selected: _type == t,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _type = t;
                          // A crisis time may be outside the free times.
                          _preferredTime = null;
                        });
                      },
                    ),
                  ),
                ),
            ],
          ),
          if (_type == AppointmentType.crisis) ...[
            const SizedBox(height: 12),
            const _CrisisNotice(),
          ],
          const SizedBox(height: 18),
          Text('Subject', style: textTheme.labelMedium),
          const SizedBox(height: 8),
          TextField(
            controller: _subjectController,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'e.g. Trouble coping with coursework',
            ),
          ),
          const SizedBox(height: 16),
          Text('Preferred date and time', style: textTheme.labelMedium),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _PickerWell(
                  icon: PhosphorIconsFill.calendarBlank,
                  label: _preferredDate == null
                      ? 'Date'
                      : DateFormat('EEE, MMM d').format(_preferredDate!),
                  filled: _preferredDate != null,
                  onTap: _pickDate,
                ),
              ),
              if (!_useSlots) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _PickerWell(
                    icon: PhosphorIconsFill.clock,
                    label: _loadingSlots
                        ? 'Loading…'
                        : _preferredTime == null
                        ? 'Time'
                        : _preferredTime!.format(context),
                    filled: _preferredTime != null,
                    onTap: () {
                      if (!_loadingSlots) _pickTime();
                    },
                  ),
                ),
              ],
            ],
          ),
          if (_useSlots) ...[
            const SizedBox(height: 10),
            if (_slots!.isEmpty)
              Text(
                'No free times that day. Please choose another date.',
                style: textTheme.bodyMedium,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in _slots!)
                    ChoiceChip(
                      label: Text(DateFormat('h:mm a').format(s)),
                      selected: _preferredTime == TimeOfDay.fromDateTime(s),
                      onSelected: (_) => setState(
                        () => _preferredTime = TimeOfDay.fromDateTime(s),
                      ),
                    ),
                ],
              ),
          ],
          const SizedBox(height: 6),
          Text(
            'Sessions run about 45 minutes. The counselor may suggest '
            'another time.',
            style: textTheme.labelMedium,
          ),
          const SizedBox(height: 16),
          Text(
            'Anything they should know? (optional)',
            style: textTheme.labelMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descriptionController,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Share as much or as little as you like',
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isBooking ? null : _submit,
              icon: _isBooking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.onPrimaryContainer,
                      ),
                    )
                  : const Icon(PhosphorIconsFill.paperPlaneTilt),
              label: const Text('Request session'),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'No Google sign-in needed.',
              style: textTheme.labelMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: const Icon(PhosphorIconsBold.arrowLeft),
            tooltip: 'Back',
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Counseling sessions',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.labelMedium?.copyWith(letterSpacing: 1.5),
  );
}

/// Request → counselor confirms → join, as three small clay steps.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  static const _steps = [
    (
      PhosphorIconsFill.paperPlaneTilt,
      'You request',
      AppColors.clayButter,
      AppColors.clayButterInk,
    ),
    (
      PhosphorIconsFill.sealCheck,
      'Counselor confirms',
      AppColors.clayMint,
      AppColors.clayMintInk,
    ),
    (
      PhosphorIconsFill.videoCamera,
      'Join the call',
      AppColors.claySky,
      AppColors.claySkyInk,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Clay(
      inset: true,
      depth: 0.5,
      color: AppColors.clayWell,
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _steps.length; i++) ...[
            Expanded(
              child: Column(
                children: [
                  ClayIconBadge(
                    icon: _steps[i].$1,
                    color: _steps[i].$3,
                    iconColor: _steps[i].$4,
                    size: 36,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _steps[i].$2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
            if (i < _steps.length - 1)
              const Padding(
                padding: EdgeInsets.only(top: 11),
                child: Icon(
                  PhosphorIconsBold.caretRight,
                  size: 14,
                  color: AppColors.outline,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final AppointmentType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Clay(
        color: selected ? type.color : AppColors.claySurface,
        borderRadius: 18,
        depth: 0.6,
        inset: selected,
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Icon(type.icon, color: type.ink, size: 22),
            const SizedBox(height: 4),
            Text(
              type.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerWell extends StatelessWidget {
  const _PickerWell({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Clay(
        inset: true,
        depth: 0.5,
        color: AppColors.clayWell,
        borderRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.inkSoft),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: filled ? FontWeight.w700 : FontWeight.w500,
                  color: filled ? AppColors.ink : AppColors.outline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CrisisNotice extends StatelessWidget {
  const _CrisisNotice();

  @override
  Widget build(BuildContext context) {
    final aurine = CrisisContacts.guidanceOffice;
    return Clay(
      color: AppColors.clayRose,
      borderRadius: 18,
      depth: 0.5,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            PhosphorIconsFill.warning,
            color: AppColors.clayRoseInk,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "If you're in immediate danger, don't wait for this "
              'appointment. Tap SOS, or call Ms. Aurine at ${aurine.phone} '
              'right now.',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppointmentTile extends StatelessWidget {
  const _AppointmentTile({required this.appointment, this.past = false});

  final Appointment appointment;
  final bool past;

  /// 0 = requested, 1 = confirmed, 2 = video link ready.
  int get _stage => switch (appointment.status) {
    AppointmentStatus.pending => 0,
    AppointmentStatus.declined => 0,
    AppointmentStatus.cancelled => 0,
    AppointmentStatus.confirmed => appointment.meetLink == null ? 1 : 2,
  };

  String get _statusLabel {
    if (appointment.status == AppointmentStatus.declined) {
      return 'Not available. You can request another time.';
    }
    if (appointment.status == AppointmentStatus.cancelled) {
      return 'Cancelled by the Guidance Office. You can request a new time.';
    }
    if (past) return 'Session ended';
    return switch (_stage) {
      0 => 'Waiting for a counselor to confirm',
      1 => 'Confirmed. Video link coming soon.',
      _ => 'Confirmed. Video call link ready.',
    };
  }

  Future<void> _open(BuildContext context, String url) async {
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (opened || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final a = appointment;
    final type = a.type;
    // Declined or cancelled: shown as closed, no progress bar.
    final declined =
        a.status == AppointmentStatus.declined ||
        a.status == AppointmentStatus.cancelled;
    final now = DateTime.now();

    return Opacity(
      opacity: past ? 0.75 : 1,
      child: GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClayIconBadge(
                  icon: type.icon,
                  color: type.color,
                  iconColor: type.ink,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.subject,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${type.label} · '
                        '${DateFormat('EEE, MMM d · h:mm a').format(a.start)}',
                        style: textTheme.bodyMedium?.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!past && !declined) ...[
              const SizedBox(height: 14),
              _Progress(stage: _stage),
            ],
            const SizedBox(height: 10),
            Text(
              _statusLabel,
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: declined
                    ? AppColors.clayRoseInk
                    : _stage == 2 && !past
                    ? AppColors.clayMintInk
                    : AppColors.inkSoft,
              ),
            ),
            if (a.counselorNote != null) ...[
              const SizedBox(height: 8),
              Clay(
                inset: true,
                depth: 0.4,
                color: AppColors.clayWell,
                borderRadius: 14,
                padding: const EdgeInsets.all(10),
                child: Text(
                  'Guidance Office: ${a.counselorNote}',
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.ink,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
            if (!past && a.isVideoReady) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (a.canJoin(now))
                    ElevatedButton.icon(
                      onPressed: () => JoinCallSheet.show(context, a.meetLink!),
                      icon: const Icon(PhosphorIconsFill.videoCamera, size: 16),
                      label: const Text('Join'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: a.meetLink!));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Meet link copied.')),
                      );
                    },
                    icon: const Icon(PhosphorIconsBold.copy, size: 16),
                    label: const Text('Copy link'),
                  ),
                  if (a.calendarEventLink != null)
                    OutlinedButton.icon(
                      onPressed: () => _open(context, a.calendarEventLink!),
                      icon: const Icon(
                        PhosphorIconsFill.calendarBlank,
                        size: 16,
                      ),
                      label: const Text('Calendar'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Requested → Confirmed → Video link, as a small three-step bar.
class _Progress extends StatelessWidget {
  const _Progress({required this.stage});

  final int stage;

  static const _labels = ['Requested', 'Confirmed', 'Video link'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 6,
                  margin: EdgeInsets.only(
                    right: i < _labels.length - 1 ? 6 : 0,
                  ),
                  decoration: BoxDecoration(
                    color: i <= stage
                        ? AppColors.clayMintInk
                        : AppColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: i == stage ? FontWeight.w700 : FontWeight.w500,
                    color: i <= stage ? AppColors.ink : AppColors.outline,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

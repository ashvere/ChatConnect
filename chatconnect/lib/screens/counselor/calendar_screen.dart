import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/appointment.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import 'counselor_widgets.dart';

/// One week of confirmed sessions and pending requests. Seven columns on a
/// wide window, a day-by-day list on a narrow one.
class CounselorCalendarScreen extends StatefulWidget {
  const CounselorCalendarScreen({super.key});

  @override
  State<CounselorCalendarScreen> createState() =>
      _CounselorCalendarScreenState();
}

class _CounselorCalendarScreenState extends State<CounselorCalendarScreen> {
  late DateTime _monday = _mondayOf(DateTime.now());
  bool _mineOnly = false;

  static DateTime _mondayOf(DateTime d) =>
      DateTime(d.year, d.month, d.day - (d.weekday - 1));

  void _move(int weeks) => setState(
    () => _monday = DateTime(
      _monday.year,
      _monday.month,
      _monday.day + 7 * weeks,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final office = context.watch<OfficeService>();
    final days = [
      for (var i = 0; i < 7; i++)
        DateTime(_monday.year, _monday.month, _monday.day + i),
    ];

    List<Appointment> on(DateTime day) =>
        service.appointments
            .where(
              (a) =>
                  (a.status == AppointmentStatus.confirmed ||
                      a.status == AppointmentStatus.pending) &&
                  DateUtils.isSameDay(a.preferredDate, day) &&
                  (!_mineOnly || a.handledBy == office.me),
            )
            .toList()
          ..sort((a, b) => a.preferredDate.compareTo(b.preferredDate));

    Widget day(DateTime d) {
      final today = DateUtils.isSameDay(d, DateTime.now());
      final next = DateTime(d.year, d.month, d.day + 1);
      final items = on(d);
      final blocks = office.myBlocks.where(
        (b) => b.start.isBefore(next) && b.end.isAfter(d),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            DateFormat('EEE d').format(d),
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: today ? AppColors.primary : AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          for (final b in blocks)
            _Entry(
              color: AppColors.surfaceContainer,
              ink: AppColors.inkSoft,
              title: b.reason ?? 'Blocked',
              time: 'You are unavailable',
            ),
          for (final a in items)
            _Entry(
              color: a.status == AppointmentStatus.pending
                  ? AppColors.clayButter
                  : a.type == AppointmentType.crisis
                  ? AppColors.clayRose
                  : AppColors.clayMint,
              ink: a.status == AppointmentStatus.pending
                  ? AppColors.clayButterInk
                  : a.type == AppointmentType.crisis
                  ? AppColors.clayRoseInk
                  : AppColors.clayMintInk,
              title: service.studentName(a.userId),
              time: DateFormat('h:mm a').format(a.preferredDate),
              detail: [
                a.type.label,
                if (a.status == AppointmentStatus.pending)
                  'Pending'
                else if (a.outcome != null)
                  a.outcome!.label
                else if (a.handledBy != null && a.handledBy != office.me)
                  service.personName(a.handledBy),
              ].join(' · '),
              onTap: () => context.go(
                '/counselor/students/${a.userId}?tab=appointments',
              ),
            ),
          if (items.isEmpty && blocks.isEmpty)
            Text('—', textAlign: TextAlign.center, style: textTheme.bodyMedium),
        ],
      );
    }

    return CounselorPage(
      title: 'Calendar',
      subtitle:
          '${DateFormat('MMM d').format(days.first)} – '
          '${DateFormat('MMM d, y').format(days.last)}',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous week',
              onPressed: () => _move(-1),
              icon: const Icon(PhosphorIconsBold.caretLeft),
            ),
            CounselorActionButton(
              icon: PhosphorIconsFill.calendarDot,
              label: 'This week',
              onTap: () => setState(() => _monday = _mondayOf(DateTime.now())),
            ),
            IconButton(
              tooltip: 'Next week',
              onPressed: () => _move(1),
              icon: const Icon(PhosphorIconsBold.caretRight),
            ),
            GlassChip(
              label: 'My sessions only',
              selected: _mineOnly,
              onTap: () => setState(() => _mineOnly = !_mineOnly),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 760
              ? GlassCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final d in days)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: day(d),
                          ),
                        ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final d in days)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: GlassCard(child: day(d)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.color,
    required this.ink,
    required this.title,
    required this.time,
    this.detail,
    this.onTap,
  });

  final Color color;
  final Color ink;
  final String title;
  final String time;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  time,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                if (detail != null)
                  Text(detail!, style: TextStyle(fontSize: 11, color: ink)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

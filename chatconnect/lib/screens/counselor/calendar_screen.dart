import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/appointment.dart';
import '../../models/office.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import 'counselor_widgets.dart';

/// A whole month of accepted sessions, pending requests and the counselor's
/// blocked times. Clicking a day lists its sessions below.
class CounselorCalendarScreen extends StatefulWidget {
  const CounselorCalendarScreen({super.key});

  @override
  State<CounselorCalendarScreen> createState() =>
      _CounselorCalendarScreenState();
}

class _CounselorCalendarScreenState extends State<CounselorCalendarScreen> {
  late DateTime _selected = DateUtils.dateOnly(DateTime.now());
  late DateTime _month = DateTime(_selected.year, _selected.month);
  bool _mineOnly = false;

  void _move(int months) => setState(() {
    _month = DateTime(_month.year, _month.month + months);
    final today = DateUtils.dateOnly(DateTime.now());
    _selected = DateUtils.isSameMonth(today, _month) ? today : _month;
  });

  void _select(DateTime day) => setState(() {
    _selected = day;
    _month = DateTime(day.year, day.month);
  });

  /// Monday on or before the 1st, through the Sunday on or after the last.
  List<DateTime> get _days {
    final lead = _month.weekday - 1;
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final weeks = ((lead + count) / 7).ceil();
    return [
      for (var i = 0; i < weeks * 7; i++)
        DateTime(_month.year, _month.month, 1 - lead + i),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final office = context.watch<OfficeService>();
    final days = _days;

    final byDay = <DateTime, List<Appointment>>{};
    for (final a in service.appointments) {
      final shown =
          a.status == AppointmentStatus.confirmed ||
          a.status == AppointmentStatus.pending;
      if (!shown || (_mineOnly && a.handledBy != office.me)) continue;
      (byDay[DateUtils.dateOnly(a.preferredDate)] ??= []).add(a);
    }
    for (final list in byDay.values) {
      list.sort((a, b) => a.preferredDate.compareTo(b.preferredDate));
    }
    List<BlockedTime> blocksOn(DateTime d) {
      final next = DateTime(d.year, d.month, d.day + 1);
      return office.myBlocks
          .where((b) => b.start.isBefore(next) && b.end.isAfter(d))
          .toList();
    }

    final selectedItems = byDay[_selected] ?? const <Appointment>[];
    final selectedBlocks = blocksOn(_selected);

    return CounselorPage(
      title: 'Calendar',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => _move(-1),
              icon: const Icon(PhosphorIconsBold.caretLeft),
            ),
            SizedBox(
              width: 180,
              child: Text(
                DateFormat('MMMM y').format(_month),
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => _move(1),
              icon: const Icon(PhosphorIconsBold.caretRight),
            ),
            CounselorActionButton(
              icon: PhosphorIconsFill.calendarDot,
              label: 'Today',
              onTap: () => _select(DateUtils.dateOnly(DateTime.now())),
            ),
            GlassChip(
              label: 'My sessions only',
              selected: _mineOnly,
              onTap: () => setState(() => _mineOnly = !_mineOnly),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            _Legend('Accepted', AppColors.clayMint, AppColors.clayMintInk),
            _Legend(
              'Accepted, crisis',
              AppColors.clayRose,
              AppColors.clayRoseInk,
            ),
            _Legend('Pending', AppColors.clayButter, AppColors.clayButterInk),
            _Legend('Blocked', AppColors.surfaceContainer, AppColors.inkSoft),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 700;
            return GlassCard(
              padding: EdgeInsets.all(wide ? 16 : 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final name in const [
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                        'Sun',
                      ])
                        Expanded(
                          child: Text(
                            wide ? name : name.substring(0, 1),
                            textAlign: TextAlign.center,
                            style: textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var w = 0; w < days.length; w += 7)
                    Row(
                      children: [
                        for (final d in days.sublist(w, w + 7))
                          Expanded(
                            child: _DayCell(
                              day: d,
                              inMonth: d.month == _month.month,
                              selected: d == _selected,
                              items: byDay[d] ?? const [],
                              blocks: blocksOn(d),
                              wide: wide,
                              nameOf: service.studentName,
                              onTap: () => _select(d),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        Text(
          DateFormat('EEEE, MMMM d').format(_selected),
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (selectedItems.isEmpty && selectedBlocks.isEmpty)
          const CounselorEmptyCard(text: 'Nothing scheduled this day.'),
        for (final b in selectedBlocks)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              color: AppColors.surfaceContainer,
              child: Text(
                'You are unavailable: '
                '${DateFormat('MMM d, h:mm a').format(b.start)} – '
                '${DateFormat('MMM d, h:mm a').format(b.end)}'
                '${b.reason == null ? '' : ' · ${b.reason}'}',
              ),
            ),
          ),
        for (final a in selectedItems)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: CounselorAppointmentCard(appointment: a),
          ),
      ],
    );
  }
}

(Color, Color) _colors(Appointment a) => switch (a) {
  _ when a.status == AppointmentStatus.pending => (
    AppColors.clayButter,
    AppColors.clayButterInk,
  ),
  _ when a.type == AppointmentType.crisis => (
    AppColors.clayRose,
    AppColors.clayRoseInk,
  ),
  _ => (AppColors.clayMint, AppColors.clayMintInk),
};

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.selected,
    required this.items,
    required this.blocks,
    required this.wide,
    required this.nameOf,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool selected;
  final List<Appointment> items;
  final List<BlockedTime> blocks;
  final bool wide;
  final String Function(String studentId) nameOf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.isSameDay(day, DateTime.now());
    final total = items.length + blocks.length;
    // Two lines fit; more becomes one line and "+N more".
    final shown = total > 2 ? 1 : 2;
    final lines = [
      for (final b in blocks)
        (b.reason ?? 'Blocked', AppColors.surfaceContainer, AppColors.inkSoft),
      for (final a in items)
        (
          '${DateFormat('h:mm a').format(a.preferredDate)} '
              '${nameOf(a.userId)}',
          _colors(a).$1,
          _colors(a).$2,
        ),
    ];

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${DateFormat('EEEE, MMMM d').format(day)}, '
          '${items.isEmpty ? 'no sessions' : '${items.length} '
                    '${items.length == 1 ? 'session' : 'sessions'}'}'
          '${blocks.isEmpty ? '' : ', you are unavailable'}',
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: inMonth ? 1 : 0.4,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: selected ? AppColors.clayLavender : AppColors.surfaceTint,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected ? AppColors.primary : AppColors.borderSubtle,
                width: selected ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: wide ? 92 : 58,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Column(
                    crossAxisAlignment: wide
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: today ? AppColors.primary : null,
                        ),
                        child: Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: today ? Colors.white : AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (wide) ...[
                        for (final (text, bg, ink) in lines.take(shown))
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                color: Color.lerp(ink, Colors.black, 0.3),
                              ),
                            ),
                          ),
                        if (total > shown)
                          Text(
                            '+${total - shown} more',
                            style: const TextStyle(
                              fontSize: 10,
                              height: 1.2,
                              color: AppColors.inkSoft,
                            ),
                          ),
                      ] else if (total > 0)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final (_, _, ink) in lines.take(3))
                              Container(
                                width: 7,
                                height: 7,
                                margin: const EdgeInsets.all(1),
                                decoration: BoxDecoration(
                                  color: ink,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.color, this.ink);

  final String label;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: ink),
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelMedium),
    ],
  );
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../constants/crisis_contacts.dart';
import '../../services/alert_notifier.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import 'counselor_widgets.dart';
import 'settings_cards.dart';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _clock(int minutes) =>
    DateFormat('h:mm a').format(DateTime(2000, 1, 1, 0, minutes));

/// Alert notifications, office hours, blocked times and out-of-office.
class CounselorSettingsScreen extends StatelessWidget {
  const CounselorSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => const CounselorPage(
    title: 'Settings',
    subtitle: 'Status, alerts, privacy, availability and assignment',
    children: [
      PresenceCard(),
      SizedBox(height: 14),
      _NotificationsCard(),
      SizedBox(height: 14),
      PrivacyCard(),
      SizedBox(height: 14),
      _OutOfOfficeCard(),
      SizedBox(height: 14),
      _HoursCard(),
      SizedBox(height: 14),
      _BlocksCard(),
      SizedBox(height: 14),
      QuickRepliesCard(),
      SizedBox(height: 14),
      RoutingCard(),
    ],
  );
}

/// A titled settings block.
class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.title,
    required this.text,
    required this.children,
  });

  final String title;
  final String text;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(text, style: textTheme.bodyMedium),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _NotificationsCard extends StatefulWidget {
  const _NotificationsCard();

  @override
  State<_NotificationsCard> createState() => _NotificationsCardState();
}

class _NotificationsCardState extends State<_NotificationsCard> {
  @override
  Widget build(BuildContext context) {
    final permission = AlertNotifier.permission;
    return SettingsCard(
      title: 'Alert notifications',
      text:
          'A sound and a browser notification when a crisis alert or a "talk '
          'to a human" request arrives. The sound repeats every minute until '
          'someone takes an urgent alert. This tab must stay open. '
          'Notifications never show a student\'s name.',
      children: [
        if (!AlertNotifier.supported)
          const Text('This browser does not support notifications.')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (permission == 'default')
                CounselorActionButton(
                  icon: PhosphorIconsFill.bellRinging,
                  label: 'Turn on notifications',
                  primary: true,
                  onTap: () async {
                    await AlertNotifier.requestPermission();
                    if (mounted) setState(() {});
                  },
                )
              else
                CounselorStatusPill(
                  label: permission == 'granted'
                      ? 'Notifications are on'
                      : 'Blocked. Allow notifications for this site in your '
                            'browser settings.',
                ),
              CounselorActionButton(
                icon: PhosphorIconsFill.speakerHigh,
                label: 'Test sound',
                onTap: AlertNotifier.chime,
              ),
            ],
          ),
      ],
    );
  }
}

class _OutOfOfficeCard extends StatefulWidget {
  const _OutOfOfficeCard();

  @override
  State<_OutOfOfficeCard> createState() => _OutOfOfficeCardState();
}

class _OutOfOfficeCardState extends State<_OutOfOfficeCard> {
  final _message = TextEditingController();
  bool _on = false;
  DateTime? _until;

  /// True once the counselor changes something, so a live update from the
  /// server doesn't overwrite what they're typing.
  bool _dirty = false;
  bool _saving = false;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final office = context.watch<OfficeService>();
    final s = office.settings;
    final away = office.awayMessage;
    if (_dirty) return;
    _on = s.outOfOffice;
    _until = s.until;
    if (_message.text != away) _message.text = away;
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final office = context.read<OfficeService>();
    if (_on && _message.text.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Write the automatic reply first.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await office.saveOutOfOffice(
        on: _on,
        message: _message.text,
        until: _until,
      );
      _dirty = false;
      messenger.showSnackBar(const SnackBar(content: Text('Saved.')));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't save. Try again.")),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final until = _until;
    return SettingsCard(
      title: 'Out-of-office reply',
      text:
          'For the whole office. Students get this reply when they message, '
          'at most once every 4 hours. Their message still shows as waiting. '
          'These contacts are always added: '
          '${CrisisContacts.all.where((c) => c.phone != null).map((c) => '${c.label} (${c.phone})').join(', ')}.',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Out of office'),
          value: _on,
          activeThumbColor: AppColors.primary,
          onChanged: (v) => setState(() {
            _on = v;
            _dirty = true;
          }),
        ),
        TextField(
          controller: _message,
          maxLines: 3,
          maxLength: 700,
          onChanged: (_) => _dirty = true,
          decoration: const InputDecoration(
            hintText:
                'e.g. The Guidance Office is closed and will reply on Monday.',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            CounselorActionButton(
              icon: PhosphorIconsFill.calendarBlank,
              label: until == null
                  ? 'Until: no end date'
                  : 'Until ${DateFormat('MMM d, h:mm a').format(until)}',
              onTap: () async {
                final picked = await pickDateTime(
                  context,
                  initial: until ?? DateTime.now().add(const Duration(days: 1)),
                );
                if (picked == null || !mounted) return;
                setState(() {
                  _until = picked;
                  _dirty = true;
                });
              },
            ),
            if (until != null)
              TextButton(
                onPressed: () => setState(() {
                  _until = null;
                  _dirty = true;
                }),
                child: const Text('Clear end date'),
              ),
            CounselorActionButton(
              icon: PhosphorIconsBold.check,
              label: _saving ? 'Saving…' : 'Save',
              primary: true,
              onTap: () {
                if (!_saving) _save();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _HoursCard extends StatelessWidget {
  const _HoursCard();

  Future<void> _add(BuildContext context) async {
    final office = context.read<OfficeService>();
    final result = await showDialog<(Set<int>, int, int)>(
      context: context,
      builder: (_) => const _HoursDialog(),
    );
    if (result == null || !context.mounted) return;
    final (days, start, end) = result;
    final overlaps = office.myHours.any(
      (h) => days.contains(h.weekday) && h.startMin < end && h.endMin > start,
    );
    if (overlaps) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('These hours overlap hours you already have.'),
        ),
      );
      return;
    }
    await runCounselorAction(context, () async {
      for (final d in days) {
        await office.addHours(d, start, end);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final office = context.watch<OfficeService>();
    final hours = office.myHours;
    return SettingsCard(
      title: 'My office hours',
      text:
          'Students choose from 45-minute times inside these hours. Crisis '
          'requests are not limited. If no counselor sets hours, students can '
          'ask for any time.',
      children: [
        if (hours.isEmpty) const Text('No hours set yet.'),
        for (final h in hours)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_weekdays[h.weekday - 1]}, ${_clock(h.startMin)} – '
                  '${_clock(h.endMin)}',
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(PhosphorIconsBold.trash, size: 18),
                onPressed: () =>
                    runCounselorAction(context, () => office.removeHours(h.id)),
              ),
            ],
          ),
        const SizedBox(height: 10),
        CounselorActionButton(
          icon: PhosphorIconsBold.plus,
          label: 'Add hours',
          onTap: () => _add(context),
        ),
      ],
    );
  }
}

/// Returns (weekdays, start minute, end minute).
class _HoursDialog extends StatefulWidget {
  const _HoursDialog();

  @override
  State<_HoursDialog> createState() => _HoursDialogState();
}

class _HoursDialogState extends State<_HoursDialog> {
  final _days = <int>{1, 2, 3, 4, 5};
  int _start = 8 * 60;
  int _end = 12 * 60;

  Future<void> _pick({required bool start}) async {
    final now = start ? _start : _end;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now ~/ 60 % 24, minute: now % 60),
    );
    if (t == null || !mounted) return;
    setState(() {
      final m = t.hour * 60 + t.minute;
      start ? _start = m : _end = m;
    });
  }

  @override
  Widget build(BuildContext context) {
    final longEnough = _end - _start >= 45;
    return AlertDialog(
      title: const Text('Add office hours'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(_weekdays[d - 1].substring(0, 3)),
                    selected: _days.contains(d),
                    onSelected: (on) =>
                        setState(() => on ? _days.add(d) : _days.remove(d)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _pick(start: true),
                  child: Text('From ${_clock(_start)}'),
                ),
                OutlinedButton(
                  onPressed: () => _pick(start: false),
                  child: Text('To ${_clock(_end)}'),
                ),
              ],
            ),
            if (!longEnough) ...[
              const SizedBox(height: 8),
              const Text(
                'Must be at least 45 minutes long.',
                style: TextStyle(color: AppColors.error),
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
          onPressed: longEnough && _days.isNotEmpty
              ? () => Navigator.pop(context, (_days, _start, _end))
              : null,
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _BlocksCard extends StatelessWidget {
  const _BlocksCard();

  Future<void> _add(BuildContext context) async {
    final office = context.read<OfficeService>();
    final messenger = ScaffoldMessenger.of(context);
    final start = await pickDateTime(context, help: 'Blocked from');
    if (start == null || !context.mounted) return;
    final end = await pickDateTime(
      context,
      initial: start.add(const Duration(hours: 1)),
      help: 'Blocked until',
    );
    if (end == null || !context.mounted) return;
    if (!end.isAfter(start)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('The end must be after the start.')),
      );
      return;
    }
    final reason = await askNote(
      context,
      title: 'Block this time',
      confirmLabel: 'Block',
      hint: 'Reason (only counselors see it, optional)',
    );
    if (reason == null || !context.mounted) return;
    await runCounselorAction(
      context,
      () => office.addBlock(
        start,
        end,
        reason.length > 200 ? reason.substring(0, 200) : reason,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final office = context.watch<OfficeService>();
    final now = DateTime.now();
    final blocks = office.myBlocks.where((b) => b.end.isAfter(now)).toList();
    final format = DateFormat('MMM d, h:mm a');
    return SettingsCard(
      title: 'Blocked times',
      text: 'Leave, meetings or holidays. Students can\'t pick these times.',
      children: [
        if (blocks.isEmpty) const Text('Nothing blocked.'),
        for (final b in blocks)
          Row(
            children: [
              Expanded(
                child: Text(
                  '${format.format(b.start)} – ${format.format(b.end)}'
                  '${b.reason == null ? '' : ' · ${b.reason}'}',
                ),
              ),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(PhosphorIconsBold.trash, size: 18),
                onPressed: () =>
                    runCounselorAction(context, () => office.removeBlock(b.id)),
              ),
            ],
          ),
        const SizedBox(height: 10),
        CounselorActionButton(
          icon: PhosphorIconsBold.plus,
          label: 'Block a time',
          onTap: () => _add(context),
        ),
      ],
    );
  }
}

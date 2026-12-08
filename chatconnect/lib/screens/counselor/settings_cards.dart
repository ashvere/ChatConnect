import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../constants/counselor_quick_replies.dart';
import '../../models/office.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import 'counselor_shell.dart';
import 'counselor_widgets.dart';
import 'sensitive_text.dart';
import 'settings_screen.dart';

/// Online / Do not disturb / Offline.
class PresenceCard extends StatelessWidget {
  const PresenceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final office = context.watch<OfficeService>();
    return SettingsCard(
      title: 'My status',
      text:
          'Other counselors see this. Do not disturb and Offline silence '
          'alerts flagged by Kai and requests for a human, but crisis-keyword '
          'and Peer Facilitator alerts always sound. '
          'Offline also stops automatic assignment to you.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in Presence.values)
              ChoiceChip(
                avatar: PresenceDot(p),
                showCheckmark: false,
                label: Text(p.label),
                selected: office.myStatus.presence == p,
                onSelected: (_) => runCounselorAction(
                  context,
                  () => office.saveStatus(presence: p),
                  done: 'You are now: ${p.label}',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final c in office.counselors)
          if (c.id != office.me)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  PresenceDot(office.statusOf(c.id).presence),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${c.fullName}: ${office.statusOf(c.id).presence.label}',
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class PrivacyCard extends StatelessWidget {
  const PrivacyCard({super.key});

  @override
  Widget build(BuildContext context) => SettingsCard(
    title: 'Screen privacy',
    text:
        'Blurs students\' words in crisis alerts and chat previews until you '
        'click them. They blur again after 30 seconds. Saved on this browser.',
    children: [
      ListenableBuilder(
        listenable: PrivacyPrefs.instance,
        builder: (context, _) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Blur sensitive messages'),
          value: PrivacyPrefs.instance.blur,
          activeThumbColor: AppColors.primary,
          onChanged: PrivacyPrefs.instance.setBlur,
        ),
      ),
    ],
  );
}

class QuickRepliesCard extends StatelessWidget {
  const QuickRepliesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final office = context.watch<OfficeService>();
    return SettingsCard(
      title: 'My quick replies',
      text:
          'Shown above the chat box, before the '
          '${counselorQuickReplies.length} standard ones. Only you see yours.',
      children: [
        for (final q in office.quickReplies)
          Row(
            children: [
              Expanded(child: Text(q.body)),
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(PhosphorIconsBold.trash, size: 18),
                onPressed: () => runCounselorAction(
                  context,
                  () => office.removeQuickReply(q.id),
                  done: 'Quick reply removed',
                ),
              ),
            ],
          ),
        const SizedBox(height: 8),
        CounselorActionButton(
          icon: PhosphorIconsBold.plus,
          label: 'Add quick reply',
          onTap: () async {
            final text = (await askNote(
              context,
              title: 'New quick reply',
              confirmLabel: 'Add',
              hint: 'Message',
            ))?.trim();
            if (text == null || text.isEmpty || !context.mounted) return;
            await runCounselorAction(
              context,
              () => office.addQuickReply(
                text.length > 500 ? text.substring(0, 500) : text,
              ),
              done: 'Quick reply added',
            );
          },
        ),
      ],
    );
  }
}

/// Automatic assignment for the whole office, and this counselor's limits.
class RoutingCard extends StatefulWidget {
  const RoutingCard({super.key});

  @override
  State<RoutingCard> createState() => _RoutingCardState();
}

class _RoutingCardState extends State<RoutingCard> {
  final _max = TextEditingController();
  final _courses = TextEditingController();
  bool _dirty = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.watch<OfficeService>().myStatus;
    if (_dirty) return;
    final max = s.maxStudents?.toString() ?? '';
    if (_max.text != max) _max.text = max;
    if (_courses.text != s.courses) _courses.text = s.courses;
  }

  @override
  void dispose() {
    _max.dispose();
    _courses.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final office = context.read<OfficeService>();
    final text = _max.text.trim();
    final max = int.tryParse(text);
    if (text.isNotEmpty && (max == null || max < 1 || max > 1000)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The limit must be a number from 1 to 1000, or empty.'),
        ),
      );
      return;
    }
    await runCounselorAction(context, () async {
      await office.saveStatus(maxStudents: (max,), courses: _courses.text);
      _dirty = false;
    }, done: 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    final office = context.watch<OfficeService>();
    return SettingsCard(
      title: 'Automatic assignment',
      text:
          'For the whole office. When an unassigned student first messages, '
          'books or triggers a crisis alert, they are assigned to a counselor '
          'who is not offline or full. Every counselor can still see and help '
          'them.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (mode, label) in const [
              ('off', 'Off'),
              ('balanced', 'Fewest students'),
              ('course', 'By course, then fewest students'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: office.settings.autoAssign == mode,
                onSelected: (_) => runCounselorAction(
                  context,
                  () => office.saveAutoAssign(mode),
                  done: 'Assignment: $label',
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'You have ${office.studentCount(office.me ?? '')} assigned students.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _max,
          keyboardType: TextInputType.number,
          onChanged: (_) => _dirty = true,
          decoration: const InputDecoration(
            hintText: 'My student limit (empty = no limit)',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _courses,
          maxLength: 500,
          onChanged: (_) => _dirty = true,
          decoration: const InputDecoration(
            hintText: 'Courses I cover, e.g. Nursing, Information Technology',
            counterText: '',
          ),
        ),
        const SizedBox(height: 10),
        CounselorActionButton(
          icon: PhosphorIconsBold.check,
          label: 'Save my limits',
          primary: true,
          onTap: _save,
        ),
      ],
    );
  }
}

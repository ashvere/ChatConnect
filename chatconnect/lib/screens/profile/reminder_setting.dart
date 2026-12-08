import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/mood_service.dart';
import '../../services/reminder_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';

/// Profile setting for Kai's daily check-in reminder: on/off, time, and a
/// preview of one of Kai's messages.
class ReminderSetting extends StatefulWidget {
  const ReminderSetting({super.key});

  @override
  State<ReminderSetting> createState() => _ReminderSettingState();
}

class _ReminderSettingState extends State<ReminderSetting> {
  bool? _enabled;
  TimeOfDay _time = ReminderService.defaultTime;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await ReminderService.isEnabled();
    final time = await ReminderService.time();
    if (mounted) {
      setState(() {
        _enabled = enabled;
        _time = time;
      });
    }
  }

  bool get _checkedInToday {
    final now = DateTime.now();
    return context.read<MoodService>().entries.any(
      (e) =>
          e.createdAt.year == now.year &&
          e.createdAt.month == now.month &&
          e.createdAt.day == now.day,
    );
  }

  Future<void> _toggle(bool on) async {
    setState(() => _enabled = on);
    final result = await ReminderService.setEnabled(
      on,
      checkedInToday: _checkedInToday,
    );
    if (!mounted) return;
    setState(() => _enabled = result);
    if (on && !result) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are off for ChatConnect. You can allow them in '
            'your phone settings.',
          ),
        ),
      );
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'When should Kai check in?',
    );
    if (picked == null || !mounted) return;
    setState(() => _time = picked);
    await ReminderService.setTime(picked, checkedInToday: _checkedInToday);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Kai will check in every day at ${picked.format(context)}.",
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final enabled = _enabled ?? true;
    return GlassCard(
      borderRadius: 20,
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
      child: Column(
        children: [
          Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/pfp.png',
                  width: 42,
                  height: 42,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Daily check-in from Kai',
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'A gentle "How are you?" once a day',
                      style: textTheme.bodyMedium?.copyWith(fontSize: 13),
                    ),
                  ],
                ),
              ),
              Switch(
                value: enabled,
                onChanged: _enabled == null ? null : _toggle,
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: enabled
                ? Padding(
                    padding: const EdgeInsets.only(top: 10, right: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: _pickTime,
                            child: Clay(
                              inset: true,
                              depth: 0.5,
                              color: AppColors.clayWell,
                              borderRadius: 16,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 11,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    PhosphorIconsFill.clock,
                                    size: 18,
                                    color: AppColors.inkSoft,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Every day at ${_time.format(context)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          onPressed: ReminderService.sendPreview,
                          child: const Text('Preview'),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

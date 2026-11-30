import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/appointment.dart';
import 'counselor_widgets.dart';

class AcceptChoice {
  const AcceptChoice(this.mode, this.start, this.note);

  final SessionMode mode;
  final DateTime start;
  final String note;
}

/// Session type, time and a message, before accepting a request. Null if
/// cancelled.
Future<AcceptChoice?> askAccept(
  BuildContext context,
  Appointment a,
  DateTime start,
) => showDialog<AcceptChoice>(
  context: context,
  builder: (_) => _AcceptDialog(appointment: a, start: start),
);

class _AcceptDialog extends StatefulWidget {
  const _AcceptDialog({required this.appointment, required this.start});

  final Appointment appointment;
  final DateTime start;

  @override
  State<_AcceptDialog> createState() => _AcceptDialogState();
}

class _AcceptDialogState extends State<_AcceptDialog> {
  SessionMode _mode = SessionMode.video;
  late DateTime _start = widget.start;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Accept appointment'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Session type'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in SessionMode.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: _mode == m,
                    onSelected: (_) => setState(() => _mode = m),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(switch (_mode) {
              SessionMode.video =>
                'A Google Meet is created and the student is invited by email.',
              SessionMode.inPerson =>
                'No Google Meet. The student sees that it is at the Guidance '
                    'Office.',
              SessionMode.chat =>
                'No Google Meet. The student sees that it is in the ChatConnect '
                    'chat.',
            }, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(DateFormat('EEE, MMM d · h:mm a').format(_start)),
                TextButton(
                  onPressed: () async {
                    final t = await pickDateTime(context, initial: _start);
                    if (t != null && mounted) setState(() => _start = t);
                  },
                  child: const Text('Change time'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'Message to the student (optional)',
                counterText: '',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Back'),
      ),
      ElevatedButton(
        onPressed: () => Navigator.pop(
          context,
          AcceptChoice(_mode, _start, _note.text.trim()),
        ),
        child: const Text('Accept session'),
      ),
    ],
  );
}

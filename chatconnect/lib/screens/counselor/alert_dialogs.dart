import 'package:flutter/material.dart';

import '../../models/crisis_alert.dart';

class ContactLog {
  const ContactLog(this.method, this.reached, this.note);

  final ContactMethod method;

  /// False for an attempt that didn't get through.
  final bool reached;
  final String note;
}

/// How the counselor reached (or tried to reach) the student. The time is
/// added when it's saved. Null if cancelled.
Future<ContactLog?> askContact(BuildContext context) => showDialog<ContactLog>(
  context: context,
  builder: (_) => const _ContactDialog(),
);

/// How an alert ended. The note is required. Null if cancelled.
Future<String?> askResolution(BuildContext context) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => const _ResolveDialog(),
);

class _ContactDialog extends StatefulWidget {
  const _ContactDialog();

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  ContactMethod? _method;
  bool _reached = true;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Log contact'),
    content: SizedBox(
      width: 440,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('How did you contact them?'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in ContactMethod.values)
                  ChoiceChip(
                    label: Text(m.label),
                    selected: _method == m,
                    onSelected: (_) => setState(() => _method = m),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text('Did you reach them?'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Yes'),
                  selected: _reached,
                  onSelected: (_) => setState(() => _reached = true),
                ),
                ChoiceChip(
                  label: const Text('No answer'),
                  selected: !_reached,
                  onSelected: (_) => setState(() => _reached = false),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              maxLines: 3,
              maxLength: 1000,
              decoration: const InputDecoration(
                hintText: 'Note (optional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The time is saved automatically.',
              style: Theme.of(context).textTheme.labelMedium,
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
        onPressed: _method == null
            ? null
            : () => Navigator.pop(
                context,
                ContactLog(_method!, _reached, _note.text.trim()),
              ),
        child: const Text('Save contact'),
      ),
    ],
  );
}

class _ResolveDialog extends StatefulWidget {
  const _ResolveDialog();

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  final _note = TextEditingController();

  // The database requires the same length.
  bool get _ready => _note.text.trim().length >= 10;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('How was this resolved?'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _note,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText:
                  'e.g. Called student, currently safe, in-person session '
                  'tomorrow.',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Required, at least 10 characters. Only counselors can read it.',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Back'),
      ),
      ElevatedButton(
        onPressed: _ready
            ? () => Navigator.pop(context, _note.text.trim())
            : null,
        child: const Text('Resolve alert'),
      ),
    ],
  );
}

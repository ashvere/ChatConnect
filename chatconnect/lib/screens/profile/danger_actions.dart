import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/chat_repository.dart';
import '../../services/journal_service.dart';
import '../../services/student_support_service.dart';

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String yes,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

void _say(ScaffoldMessengerState messenger, String text) =>
    messenger.showSnackBar(SnackBar(content: Text(text)));

/// Erases the Kai conversation from this phone.
Future<void> clearAiData(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final chat = context.read<ChatRepository>();
  final yes = await _confirm(
    context,
    title: 'Clear AI data?',
    text:
        'Your conversation with Kai will be erased from this phone. Crisis '
        'alerts already sent to the Guidance Office stay with them.',
    yes: 'Clear',
  );
  if (!yes) return;
  chat.clearKaiHistory();
  _say(messenger, 'Your conversation with Kai was cleared.');
}

/// Asks the Guidance Office to delete the account, then signs out. See
/// supabase/migrations/20261202000000_account_deletion.sql.
Future<void> requestAccountDeletion(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final support = context.read<StudentSupportService>();
  final journal = context.read<JournalService>();
  final chat = context.read<ChatRepository>();
  final auth = context.read<AuthService>();
  final yes = await _confirm(
    context,
    title: 'Delete your account?',
    text:
        'Right away: your mood check-ins, and the journal and Kai '
        'conversation on this phone, are erased for good.\n\n'
        'Next: the Guidance Office checks your records and deletes the rest '
        'of your account. Until then you can log in and cancel.\n\n'
        'If you are going through something hard, you can message the '
        'Guidance Office or use SOS any time.',
    yes: 'Delete my account',
  );
  if (!yes) return;
  try {
    await support.requestAccountDeletion();
  } catch (_) {
    _say(
      messenger,
      "Couldn't send the request. Check your connection and try again.",
    );
    return;
  }
  final erased = await journal.clear();
  chat.clearKaiHistory();
  _say(
    messenger,
    erased
        ? 'Request sent. The Guidance Office will delete your account.'
        : "Request sent, but the journal on this phone couldn't be erased.",
  );
  try {
    await auth.signOut();
  } catch (e) {
    debugPrint('Sign-out failed: ${e.runtimeType}');
  }
}

Future<void> cancelAccountDeletion(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final support = context.read<StudentSupportService>();
  final yes = await _confirm(
    context,
    title: 'Keep your account?',
    text:
        'The Guidance Office will no longer delete it. What was already '
        'erased cannot be brought back.',
    yes: 'Keep my account',
  );
  if (!yes) return;
  try {
    await support.cancelAccountDeletion();
    _say(messenger, 'Your account will be kept.');
  } catch (_) {
    _say(messenger, "Couldn't cancel the request. Please try again.");
  }
}

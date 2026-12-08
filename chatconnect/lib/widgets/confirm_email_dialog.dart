import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import 'resend_confirmation_button.dart';

/// Asks for the code from the sign-up confirmation email. Confirming signs
/// the student in; pops true then.
class ConfirmEmailDialog extends StatefulWidget {
  const ConfirmEmailDialog({
    super.key,
    required this.email,
    this.justSent = false,
  });

  final String email;

  /// True right after sign-up, when the email was only just sent.
  final bool justSent;

  static Future<bool?> show(
    BuildContext context, {
    required String email,
    bool justSent = false,
  }) => showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => ConfirmEmailDialog(email: email, justSent: justSent),
  );

  @override
  State<ConfirmEmailDialog> createState() => _ConfirmEmailDialogState();
}

class _ConfirmEmailDialogState extends State<ConfirmEmailDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Enter the code from the email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthService>().confirmEmail(
        email: widget.email,
        code: _code.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Confirm your email'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'We emailed a code to ${widget.email}. Enter it here to '
              'finish creating your account.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Code from the email',
              ),
              onSubmitted: (_) => _busy ? null : _confirm(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
            const SizedBox(height: 8),
            ResendConfirmationButton(
              email: widget.email,
              startOnCooldown: widget.justSent,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Later'),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _confirm,
          child: Text(_busy ? 'Please wait…' : 'Confirm'),
        ),
      ],
    ),
  );
}

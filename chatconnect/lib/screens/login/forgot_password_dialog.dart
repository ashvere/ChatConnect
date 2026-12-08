import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';

/// Emails a reset code, then sets a new password with it. Pops true when the
/// password was changed.
class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({super.key, this.email = ''});

  final String email;

  static Future<bool?> show(BuildContext context, {String email = ''}) =>
      showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ForgotPasswordDialog(email: email),
      );

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late final AuthService _auth = context.read<AuthService>();
  bool _sent = false;
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth; // read now: not allowed in dispose
  }

  @override
  void dispose() {
    // Leaving halfway must not leave the student signed in.
    if (!_done) _auth.cancelPasswordReset();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _send() {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Enter your WVSU email address.');
      return;
    }
    _run(() async {
      await _auth.sendPasswordReset(email);
      if (mounted) setState(() => _sent = true);
    });
  }

  void _reset() {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'Enter the code from the email.');
      return;
    }
    if (_password.text.length < 8) {
      setState(() => _error = 'Use at least 8 characters.');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = 'The passwords do not match.');
      return;
    }
    _run(() async {
      await _auth.resetPassword(
        email: _email.text.trim(),
        code: _code.text.trim(),
        newPassword: _password.text,
      );
      _done = true;
      if (mounted) Navigator.of(context).pop(true);
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Reset your password'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_sent) ...[
              const Text('We will email you a code to set a new password.'),
              const SizedBox(height: 12),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(hintText: 'WVSU Email'),
              ),
            ] else ...[
              Text(
                'If ${_email.text.trim()} has an account, we emailed a code '
                'to it.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  hintText: 'Code from the email',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'New password'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(
                  hintText: 'New password again',
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _busy ? null : (_sent ? _reset : _send),
          child: Text(
            _busy
                ? 'Please wait…'
                : _sent
                ? 'Set new password'
                : 'Send code',
          ),
        ),
      ],
    ),
  );
}

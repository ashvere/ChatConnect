import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';

/// "Resend confirmation email" link with its own sending state, result
/// message and a short cooldown (Supabase only allows one resend a minute).
class ResendConfirmationButton extends StatefulWidget {
  const ResendConfirmationButton({
    super.key,
    required this.email,
    this.startOnCooldown = false,
  });

  final String email;

  /// True right after an email was just sent (e.g. after sign-up), so the
  /// student isn't offered a resend that Supabase would refuse.
  final bool startOnCooldown;

  @override
  State<ResendConfirmationButton> createState() =>
      _ResendConfirmationButtonState();
}

class _ResendConfirmationButtonState extends State<ResendConfirmationButton> {
  static const _cooldown = 60;

  bool _sending = false;
  int _secondsLeft = 0;
  String? _message;
  bool _isError = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.startOnCooldown) _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    _secondsLeft = _cooldown;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _resend() async {
    setState(() {
      _sending = true;
      _message = null;
    });
    try {
      await context.read<AuthService>().resendConfirmation(widget.email);
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = 'Sent! Check your inbox and spam folder.';
        _startCooldown();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _secondsLeft > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          onPressed: _sending || waiting ? null : _resend,
          child: _sending
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  waiting
                      ? 'Resend confirmation email (${_secondsLeft}s)'
                      : 'Resend confirmation email',
                ),
        ),
        if (_message != null)
          Text(
            _message!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: _isError ? AppColors.error : AppColors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

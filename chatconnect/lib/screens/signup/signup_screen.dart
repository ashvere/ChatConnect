import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/user_profile.dart';
import '../../services/auth_service.dart';
import '../../services/terms_consent.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';
import '../../widgets/resend_confirmation_button.dart';

/// Create Account screen for new students: name, WVSU school ID, WVSU email,
/// gender, birthday and password. Counselor accounts are never made here.
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _schoolIdController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  Gender? _gender;
  DateTime? _birthday;
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _triedSubmit = false;
  String? _error;

  /// WVSU school ID: 4 digits, 4 digits, then 1-4 letters.
  static final _schoolIdPattern = RegExp(r'^\d{4}-\d{4}-[A-Z]{1,4}$');
  static const _emailDomain = '@wvsu.edu.ph';

  @override
  void dispose() {
    _nameController.dispose();
    _schoolIdController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 18, 1, 1),
      firstDate: DateTime(now.year - 80),
      lastDate: DateTime(now.year - 10, now.month, now.day),
      helpText: 'Select your birthday',
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (picked != null) setState(() => _birthday = picked);
  }

  Future<void> _submit() async {
    setState(() {
      _triedSubmit = true;
      _error = null;
    });
    final formOk = _formKey.currentState!.validate();
    if (!formOk || _gender == null || _birthday == null) return;

    setState(() => _submitting = true);
    try {
      final signedIn = await context.read<AuthService>().signUp(
        fullName: _nameController.text,
        studentId: _schoolIdController.text,
        email: _emailController.text,
        password: _passwordController.text,
        gender: _gender,
        birthday: _birthday,
        acceptedTermsVersion: context.read<TermsConsent>().acceptedVersion,
      );
      if (!mounted) return;
      if (!signedIn) {
        final email = _emailController.text.trim().toLowerCase();
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Check your email'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'We sent a confirmation link to $email. '
                  'Open it, then come back and log in.',
                ),
                const SizedBox(height: 12),
                ResendConfirmationButton(email: email, startOnCooldown: true),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        if (mounted) {
          context.go('/login');
          // Saved with the account; the next sign-up must agree again.
          context.read<TermsConsent>().clear();
        }
      } else {
        // Signed in right away: the router moves to the dashboard.
        context.read<TermsConsent>().clear();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _formatDate(DateTime d) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  InputDecoration _decoration(String hint, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      prefixIcon: Icon(icon, color: AppColors.onSurfaceVariant),
      hintText: hint,
      suffixIcon: suffix,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        tooltip: 'Back',
                        icon: const Icon(PhosphorIconsRegular.arrowLeft),
                        onPressed: () => context.go('/onboarding'),
                      ),
                    ),
                    Image.asset('assets/logo.png', height: 56),
                    const SizedBox(height: 20),
                    GlassCard(
                      child: Form(
                        key: _formKey,
                        autovalidateMode: _triedSubmit
                            ? AutovalidateMode.onUserInteraction
                            : AutovalidateMode.disabled,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Create your account',
                              textAlign: TextAlign.center,
                              style: textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'For WVSU students',
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: _decoration(
                                'Full name',
                                PhosphorIconsRegular.user,
                              ),
                              validator: (v) => (v ?? '').trim().length < 2
                                  ? 'Please enter your full name.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _schoolIdController,
                              textCapitalization: TextCapitalization.characters,
                              textInputAction: TextInputAction.next,
                              decoration: _decoration(
                                'School ID',
                                PhosphorIconsRegular.identificationCard,
                              ),
                              validator: (v) {
                                final id = (v ?? '').trim().toUpperCase();
                                if (id.isEmpty) {
                                  return 'Please enter your school ID.';
                                }
                                if (!_schoolIdPattern.hasMatch(id)) {
                                  return 'Use the format 0000-0000-XX.';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              textInputAction: TextInputAction.next,
                              decoration: _decoration(
                                'WVSU email (name@wvsu.edu.ph)',
                                PhosphorIconsRegular.envelopeSimple,
                              ),
                              validator: (v) {
                                final email = (v ?? '').trim().toLowerCase();
                                if (email.isEmpty) {
                                  return 'Please enter your WVSU email.';
                                }
                                if (!email.endsWith(_emailDomain) ||
                                    email.length <= _emailDomain.length) {
                                  return 'Use your WVSU email ($_emailDomain).';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<Gender>(
                              initialValue: _gender,
                              decoration: _decoration(
                                'Gender',
                                PhosphorIconsRegular.genderIntersex,
                              ),
                              items: [
                                for (final g in Gender.values)
                                  DropdownMenuItem(
                                    value: g,
                                    child: Text(g.label),
                                  ),
                              ],
                              onChanged: (g) => setState(() => _gender = g),
                              validator: (g) =>
                                  g == null ? 'Please choose an option.' : null,
                            ),
                            const SizedBox(height: 16),
                            InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: _pickBirthday,
                              child: InputDecorator(
                                decoration:
                                    _decoration(
                                      'Birthday',
                                      PhosphorIconsRegular.cake,
                                    ).copyWith(
                                      errorText:
                                          _triedSubmit && _birthday == null
                                          ? 'Please select your birthday.'
                                          : null,
                                    ),
                                isEmpty: _birthday == null,
                                child: _birthday == null
                                    ? null
                                    : Text(_formatDate(_birthday!)),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.next,
                              decoration: _decoration(
                                'Password (at least 8 characters)',
                                PhosphorIconsRegular.lockKey,
                                suffix: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? PhosphorIconsRegular.eye
                                        : PhosphorIconsRegular.eyeSlash,
                                    color: AppColors.onSurfaceVariant,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                              ),
                              validator: (v) => (v ?? '').length < 8
                                  ? 'Use at least 8 characters.'
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _confirmController,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: _decoration(
                                'Confirm password',
                                PhosphorIconsRegular.lockKey,
                              ),
                              validator: (v) => v != _passwordController.text
                                  ? 'Passwords do not match.'
                                  : null,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: const TextStyle(color: AppColors.error),
                              ),
                            ],
                            const SizedBox(height: 24),
                            ElevatedButton(
                              onPressed: _submitting ? null : _submit,
                              child: _submitting
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Create Account'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => context.go('/login'),
                      child: const Text(
                        'Already have an account? Log in',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'You agreed to the Terms of Care, including the '
                      'privacy notice.',
                      textAlign: TextAlign.center,
                      style: textTheme.labelMedium,
                    ),
                    TextButton(
                      onPressed: () => context.push('/terms?review=1'),
                      child: const Text('Read the Terms of Care'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

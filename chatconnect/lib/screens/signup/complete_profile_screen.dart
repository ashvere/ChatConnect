import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/user_profile.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';

/// Asked once after the first Google login: Google doesn't know the school
/// ID, gender or birthday, and the Guidance Office identifies students by
/// their school ID.
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: context.read<AuthService>().currentUser?.fullName ?? '',
  );
  final _schoolId = TextEditingController();
  Gender? _gender;
  DateTime? _birthday;
  bool _tried = false;
  bool _saving = false;
  String? _error;

  /// Same rule as the Create Account screen.
  static final _schoolIdPattern = RegExp(r'^\d{4}-\d{4}-[A-Z]{1,4}$');

  @override
  void dispose() {
    _name.dispose();
    _schoolId.dispose();
    super.dispose();
  }

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 18),
      firstDate: DateTime(now.year - 80),
      lastDate: DateTime(now.year - 10, now.month, now.day),
      helpText: 'Birthday',
    );
    if (picked != null && mounted) setState(() => _birthday = picked);
  }

  Future<void> _save() async {
    setState(() {
      _tried = true;
      _error = null;
    });
    if (!_formKey.currentState!.validate() || _birthday == null) return;
    setState(() => _saving = true);
    try {
      // The router moves to the dashboard once this succeeds.
      await context.read<AuthService>().completeProfile(
        fullName: _name.text,
        studentId: _schoolId.text,
        gender: _gender!,
        birthday: _birthday!,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(String hint, IconData icon) => InputDecoration(
    prefixIcon: Icon(icon, color: AppColors.onSurfaceVariant),
    hintText: hint,
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final email = context.watch<AuthService>().currentUser?.email ?? '';
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Image.asset('assets/logo.png', height: 56),
                    const SizedBox(height: 20),
                    GlassCard(
                      child: Form(
                        key: _formKey,
                        autovalidateMode: _tried
                            ? AutovalidateMode.onUserInteraction
                            : AutovalidateMode.disabled,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Complete your profile',
                              textAlign: TextAlign.center,
                              style: textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Signed in as $email',
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 24),
                            TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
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
                              controller: _schoolId,
                              textCapitalization: TextCapitalization.characters,
                              decoration: _decoration(
                                'School ID',
                                PhosphorIconsRegular.identificationCard,
                              ),
                              validator: (v) {
                                final id = (v ?? '').trim().toUpperCase();
                                if (id.isEmpty) {
                                  return 'Please enter your school ID.';
                                }
                                return _schoolIdPattern.hasMatch(id)
                                    ? null
                                    : 'Use the format 0000-0000-XX.';
                              },
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<Gender>(
                              initialValue: _gender,
                              isExpanded: true,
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
                              onChanged: (g) => _gender = g,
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
                                      errorText: _tried && _birthday == null
                                          ? 'Please select your birthday.'
                                          : null,
                                    ),
                                isEmpty: _birthday == null,
                                child: _birthday == null
                                    ? null
                                    : Text(
                                        DateFormat.yMMMMd().format(_birthday!),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Check your school ID. You cannot change it '
                              'later.',
                              style: textTheme.labelMedium,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: const TextStyle(color: AppColors.error),
                              ),
                            ],
                            const SizedBox(height: 20),
                            ElevatedButton(
                              onPressed: _saving ? null : _save,
                              child: Text(_saving ? 'Saving…' : 'Continue'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => context.read<AuthService>().signOut(),
                      child: const Text('Use a different account'),
                    ),
                    TextButton.icon(
                      onPressed: () => context.push('/sos'),
                      icon: const Icon(
                        PhosphorIconsFill.firstAidKit,
                        color: AppColors.error,
                      ),
                      label: const Text(
                        'Need help now? Open SOS',
                        style: TextStyle(color: AppColors.error),
                      ),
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

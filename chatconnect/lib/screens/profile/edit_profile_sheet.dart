import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/user_profile.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';

/// Edit Profile: name, course, gender and birthday. School ID and email are
/// shown but locked; the school ID is how the Guidance Office identifies a
/// student, and the email is their login.
class EditProfileSheet extends StatefulWidget {
  const EditProfileSheet({super.key, required this.user});

  final UserProfile user;

  /// Returns true if the profile was saved.
  static Future<bool?> show(BuildContext context, UserProfile user) {
    return showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditProfileSheet(user: user),
    );
  }

  @override
  State<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.fullName);
  late final _course = TextEditingController(text: widget.user.course);
  late Gender? _gender = widget.user.gender;
  late DateTime? _birthday = widget.user.birthday;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _course.dispose();
    super.dispose();
  }

  bool get _changed =>
      _name.text.trim() != widget.user.fullName ||
      _course.text.trim() != widget.user.course ||
      _gender != widget.user.gender ||
      _birthday != widget.user.birthday;

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 18, 1, 1),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 10, now.month, now.day),
      helpText: 'Select your birthday',
    );
    if (picked != null) setState(() => _birthday = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await context.read<AuthService>().updateProfile(
        fullName: _name.text,
        course: _course.text,
        gender: _gender,
        birthday: _birthday,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
      return;
    }
    if (!mounted) return;
    HapticFeedback.lightImpact();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Form(
              key: _formKey,
              onChanged: () => setState(() {}),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 5,
                      decoration: BoxDecoration(
                        color: AppColors.outlineVariant,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Edit profile', style: textTheme.headlineSmall),
                  const SizedBox(height: 18),
                  _label(textTheme, 'Full name'),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      hintText: 'Your name',
                      counterText: '',
                      prefixIcon: Icon(PhosphorIconsFill.user),
                    ),
                    validator: (v) => (v ?? '').trim().length < 2
                        ? 'Please enter your name.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  _label(textTheme, 'Course'),
                  TextFormField(
                    controller: _course,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      hintText: 'e.g. BS Information Technology',
                      counterText: '',
                      prefixIcon: Icon(PhosphorIconsFill.graduationCap),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _label(textTheme, 'Gender'),
                  Row(
                    children: [
                      for (final g in Gender.values)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: g == Gender.values.last ? 0 : 8,
                            ),
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _gender = g);
                              },
                              child: Clay(
                                color: _gender == g
                                    ? AppColors.clayLavender
                                    : AppColors.claySurface,
                                inset: _gender == g,
                                depth: 0.6,
                                borderRadius: 18,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                  horizontal: 4,
                                ),
                                child: Text(
                                  g.label,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: _gender == g
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _label(textTheme, 'Birthday'),
                  GestureDetector(
                    onTap: _pickBirthday,
                    child: Clay(
                      inset: true,
                      depth: 0.5,
                      color: AppColors.clayWell,
                      borderRadius: 20,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 15,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            PhosphorIconsFill.cake,
                            color: AppColors.inkSoft,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _birthday == null
                                  ? 'Select your birthday'
                                  : DateFormat.yMMMMd().format(_birthday!),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: _birthday == null
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                                color: _birthday == null
                                    ? AppColors.outline
                                    : AppColors.ink,
                              ),
                            ),
                          ),
                          const Icon(
                            PhosphorIconsBold.caretRight,
                            color: AppColors.outline,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _LockedInfo(
                    icon: PhosphorIconsFill.identificationCard,
                    label: 'School ID',
                    value: widget.user.studentId.isEmpty
                        ? 'Not set'
                        : widget.user.studentId,
                  ),
                  const SizedBox(height: 8),
                  _LockedInfo(
                    icon: PhosphorIconsFill.envelopeSimple,
                    label: 'Email',
                    value: widget.user.email,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'To change your school ID or email, contact the WVSU '
                    'Guidance Office.',
                    style: textTheme.labelMedium,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Clay(
                      color: AppColors.clayRose,
                      depth: 0.4,
                      borderRadius: 16,
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving || !_changed ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: AppColors.onPrimaryContainer,
                              ),
                            )
                          : const Text('Save changes'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(TextTheme textTheme, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: textTheme.labelMedium),
  );
}

class _LockedInfo extends StatelessWidget {
  const _LockedInfo({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Clay(
      color: AppColors.surfaceContainer,
      depth: 0,
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: AppColors.inkSoft, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.outline,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.inkSoft,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            PhosphorIconsFill.lock,
            color: AppColors.outline,
            size: 16,
          ),
        ],
      ),
    );
  }
}

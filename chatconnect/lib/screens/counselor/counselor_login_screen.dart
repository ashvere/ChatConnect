import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/backend_config.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';

/// Sign-in for the Guidance Office web app: a Guidance Counselor (then the
/// staff ID step) or an approved Peer Facilitator (their student account).
class CounselorLoginScreen extends StatefulWidget {
  const CounselorLoginScreen({super.key});

  @override
  State<CounselorLoginScreen> createState() => _CounselorLoginScreenState();
}

class _CounselorLoginScreenState extends State<CounselorLoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _asPeer = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<AuthService>().signIn(
        identifier: _emailController.text,
        password: _passwordController.text,
        asPeer: _asPeer,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Image.asset('assets/logo.png', height: 56),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.verifiedContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'GUIDANCE OFFICE PORTAL',
                        style: textTheme.labelMedium?.copyWith(
                          color: AppColors.verified,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Portal Sign In',
                            textAlign: TextAlign.center,
                            style: textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Who is signing in?',
                            textAlign: TextAlign.center,
                            style: textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: false,
                                icon: Icon(
                                  PhosphorIconsFill.identificationBadge,
                                ),
                                label: Text('Guidance Counselor'),
                              ),
                              ButtonSegment(
                                value: true,
                                icon: Icon(PhosphorIconsFill.usersThree),
                                label: Text('Peer Facilitator'),
                              ),
                            ],
                            selected: {_asPeer},
                            onSelectionChanged: _submitting
                                ? null
                                : (v) => setState(() {
                                    _asPeer = v.first;
                                    _error = null;
                                  }),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _asPeer
                                ? 'Use your student email and password. You '
                                      'will see only your peer chats.'
                                : 'Use your staff email and password, then '
                                      'your staff ID.',
                            textAlign: TextAlign.center,
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(
                                PhosphorIconsRegular.envelope,
                                color: AppColors.onSurfaceVariant,
                              ),
                              hintText: _asPeer
                                  ? 'Student email'
                                  : 'Staff email',
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            onSubmitted: (_) => _submitting ? null : _submit(),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(
                                PhosphorIconsRegular.lockKey,
                                color: AppColors.onSurfaceVariant,
                              ),
                              hintText: 'Password',
                              suffixIcon: IconButton(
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
                                : const Text('Sign In'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      BackendConfig.supabaseEnabled
                          ? 'Counselor accounts are set up by the system '
                                'administrator. Peer Facilitators sign in with '
                                'their student account once a counselor '
                                'approves them.'
                          : 'Offline demo: any email and password signs in '
                                'as the sample counselor.',
                      textAlign: TextAlign.center,
                      style: textTheme.labelMedium?.copyWith(
                        color: AppColors.primary,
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

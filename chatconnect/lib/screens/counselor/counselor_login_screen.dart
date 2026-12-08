import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/backend_config.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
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
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
    );
    final form = GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Portal Sign In',
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Who is signing in?',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          _RolePicker(
            asPeer: _asPeer,
            onChanged: _submitting
                ? null
                : (v) => setState(() {
                    _asPeer = v;
                    _error = null;
                  }),
          ),
          const SizedBox(height: 12),
          Text(
            _asPeer
                ? 'Use your student email and password, then '
                      'your school ID.'
                : 'Use your staff email and password, then '
                      'your staff ID.',
            textAlign: TextAlign.center,
            style: textTheme.labelMedium?.copyWith(color: AppColors.inkSoft),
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
              hintText: _asPeer ? 'Student email' : 'Staff email',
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
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.error)),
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
    );
    final footer = Text(
      BackendConfig.supabaseEnabled
          ? 'Counselor accounts are set up by the system '
                'administrator. Peer Facilitators sign in with '
                'their student account once a counselor '
                'approves them.'
          : 'Offline demo: any email and password signs in '
                'as the sample counselor.',
      textAlign: TextAlign.center,
      style: textTheme.labelMedium?.copyWith(color: AppColors.inkSoft),
    );
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              // Desktop: a clay brand panel beside the form.
              child: wide
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Row(
                        children: [
                          Expanded(child: _BrandPanel(pill: pill)),
                          const SizedBox(width: 32),
                          SizedBox(
                            width: 440,
                            child: Column(
                              children: [
                                form,
                                const SizedBox(height: 16),
                                footer,
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Column(
                        children: [
                          Image.asset('assets/logo.png', height: 56),
                          const SizedBox(height: 8),
                          pill,
                          const SizedBox(height: 24),
                          form,
                          const SizedBox(height: 16),
                          footer,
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

/// Guidance Counselor or Peer Facilitator, as two clay tiles in a pressed-in
/// tray: the chosen one rises out of it.
class _RolePicker extends StatelessWidget {
  const _RolePicker({required this.asPeer, required this.onChanged});

  final bool asPeer;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Clay(
      inset: true,
      color: AppColors.clayWell,
      borderRadius: 26,
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          Expanded(
            child: _RoleTile(
              label: 'Guidance Counselor',
              caption: 'Staff',
              icon: PhosphorIconsFill.identificationBadge,
              tint: AppColors.clayMint,
              ink: AppColors.clayMintInk,
              selected: !asPeer,
              onTap: onChanged == null ? null : () => onChanged!(false),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _RoleTile(
              label: 'Peer Facilitator',
              caption: 'Student',
              icon: PhosphorIconsFill.usersThree,
              tint: AppColors.claySky,
              ink: AppColors.claySkyInk,
              selected: asPeer,
              onTap: onChanged == null ? null : () => onChanged!(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.label,
    required this.caption,
    required this.icon,
    required this.tint,
    required this.ink,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String caption;
  final IconData icon;
  final Color tint;
  final Color ink;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      child: MouseRegion(
        cursor: onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 180),
            scale: selected ? 1 : 0.97,
            child: Clay(
              borderRadius: 20,
              depth: selected ? 0.8 : 0,
              color: selected ? AppColors.claySurface : Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
              child: Column(
                children: [
                  AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: selected ? 1 : 0.55,
                    child: ClayIconBadge(
                      icon: icon,
                      color: tint,
                      iconColor: ink,
                      size: 44,
                      depth: selected ? 0.5 : 0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: selected ? AppColors.ink : AppColors.inkSoft,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: textTheme.labelSmall?.copyWith(
                      color: selected ? ink : AppColors.outline,
                      fontWeight: FontWeight.w700,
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
}

/// Left side of the sign-in page on wide screens: what the portal is for.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.pill});

  final Widget pill;

  static const _features = [
    (
      PhosphorIconsFill.chatsCircle,
      AppColors.claySky,
      AppColors.claySkyInk,
      'Chats with students',
      'Reply to students and peers in real time.',
    ),
    (
      PhosphorIconsFill.bellRinging,
      AppColors.clayRose,
      AppColors.clayRoseInk,
      'Crisis alerts',
      'Urgent alerts reach the Guidance Office right away.',
    ),
    (
      PhosphorIconsFill.usersThree,
      AppColors.clayMint,
      AppColors.clayMintInk,
      'Peer Facilitators',
      'Approved students answer their own peer chats.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Clay(
      borderRadius: 36,
      padding: const EdgeInsets.all(36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Image.asset('assets/logo.png', height: 64),
          const SizedBox(height: 14),
          pill,
          const SizedBox(height: 24),
          Text(
            'Support for every WVSU student',
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Answer chats, follow up on crisis alerts and keep appointments '
            'in one place.',
            style: textTheme.bodyLarge?.copyWith(color: AppColors.inkSoft),
          ),
          const SizedBox(height: 28),
          for (final (icon, tint, ink, title, text) in _features)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                children: [
                  ClayIconBadge(icon: icon, color: tint, iconColor: ink),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          text,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

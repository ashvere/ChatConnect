import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../constants/terms_of_care.dart';
import '../../services/auth_service.dart';
import '../../services/terms_consent.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/gradient_background.dart';

/// Scrollable Terms of Care.
///
/// Agreement mode (default) is required during onboarding: before Create
/// Account, and again after login when the student hasn't agreed to the
/// current [TermsOfCare.version]. "I Agree" stays disabled until the
/// student has scrolled to the end and ticked both boxes.
///
/// With [reviewOnly] (`/terms?review=1`) it's just for reading, opened from
/// the login screen or Profile.
class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key, this.reviewOnly = false});

  final bool reviewOnly;

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  final _scroll = ScrollController();
  double _progress = 0;
  bool _readToEnd = false;
  bool _agreeTerms = false;
  bool _understandAi = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    // Short screens (e.g. web on a tall monitor) may not need to scroll.
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    final progress = max <= 0
        ? 1.0
        : (_scroll.position.pixels / max).clamp(0.0, 1.0);
    final atEnd = progress >= 0.98;
    if (progress != _progress || (atEnd && !_readToEnd)) {
      setState(() {
        _progress = progress;
        if (atEnd) _readToEnd = true;
      });
    }
  }

  bool get _canAgree => _readToEnd && _agreeTerms && _understandAi && !_saving;

  Future<void> _agree() async {
    final auth = context.read<AuthService>();
    if (auth.currentUser == null) {
      // Before sign-up: remember the agreement; it's saved with the account.
      context.read<TermsConsent>().accept();
      context.go('/signup');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      // The router moves on to the dashboard once the profile updates.
      await auth.acceptTerms(TermsOfCare.version);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _decline() async {
    final auth = context.read<AuthService>();
    context.read<TermsConsent>().clear();
    if (auth.currentUser != null) {
      // Signed in but won't agree to the updated terms: sign out.
      await auth.signOut();
    } else if (mounted) {
      context.go('/onboarding');
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final signedIn = context.watch<AuthService>().currentUser != null;
    final review = widget.reviewOnly;

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(
                      review: review,
                      updated: signedIn && !review,
                      onClose: review ? _close : null,
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Clay(
                        borderRadius: 24,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Column(
                            children: [
                              LinearProgressIndicator(
                                value: _progress,
                                minHeight: 4,
                                backgroundColor: AppColors.clayWell,
                                color: AppColors.primaryContainer,
                              ),
                              Expanded(
                                child: Scrollbar(
                                  controller: _scroll,
                                  thumbVisibility: true,
                                  child: ListView(
                                    controller: _scroll,
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      16,
                                      20,
                                      24,
                                    ),
                                    children: [
                                      Text(
                                        'Effective ${TermsOfCare.effectiveDate}'
                                        ' · Please read all of it.',
                                        style: textTheme.labelMedium,
                                      ),
                                      const SizedBox(height: 16),
                                      for (final s in TermsOfCare.sections)
                                        _SectionView(section: s),
                                      Center(
                                        child: Text(
                                          '— End of Terms of Care —',
                                          style: textTheme.labelMedium,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (!review) ...[
                      const SizedBox(height: 12),
                      _AgreementPanel(
                        readToEnd: _readToEnd,
                        agreeTerms: _agreeTerms,
                        understandAi: _understandAi,
                        onAgreeTerms: (v) => setState(() => _agreeTerms = v),
                        onUnderstandAi: (v) =>
                            setState(() => _understandAi = v),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _saving ? null : _decline,
                              child: Text(
                                signedIn ? 'Decline & Log Out' : 'Decline',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _canAgree ? _agree : null,
                              child: _saving
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('I Agree'),
                            ),
                          ),
                        ],
                      ),
                    ],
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

class _Header extends StatelessWidget {
  const _Header({required this.review, required this.updated, this.onClose});

  final bool review;

  /// Signed-in student being asked to agree to a newer version.
  final bool updated;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final subtitle = review
        ? 'How ChatConnect and Kai work, and how your data is handled.'
        : updated
        ? 'Our terms have been updated. Please read and agree to continue.'
        : 'Before you create an account, please read and agree to these.';
    return Row(
      children: [
        const ClayIconBadge(
          icon: PhosphorIconsFill.scroll,
          color: AppColors.clayButter,
          iconColor: AppColors.clayButterInk,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Terms of Care',
                style: textTheme.headlineSmall?.copyWith(color: AppColors.ink),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: textTheme.bodySmall),
            ],
          ),
        ),
        if (onClose != null)
          IconButton(
            tooltip: 'Close',
            onPressed: onClose,
            icon: const Icon(PhosphorIconsBold.x, color: AppColors.inkSoft),
          ),
      ],
    );
  }
}

class _SectionView extends StatelessWidget {
  const _SectionView({required this.section});

  final TermsSection section;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (section.important) ...[
              const Icon(
                PhosphorIconsFill.warningCircle,
                size: 18,
                color: AppColors.clayRoseInk,
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                section.title,
                style: textTheme.titleMedium?.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final p in section.paragraphs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              p,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.ink,
                height: 1.45,
              ),
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: section.important
          ? Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              decoration: BoxDecoration(
                color: AppColors.clayRose,
                borderRadius: BorderRadius.circular(18),
              ),
              child: body,
            )
          : body,
    );
  }
}

class _AgreementPanel extends StatelessWidget {
  const _AgreementPanel({
    required this.readToEnd,
    required this.agreeTerms,
    required this.understandAi,
    required this.onAgreeTerms,
    required this.onUnderstandAi,
  });

  final bool readToEnd;
  final bool agreeTerms;
  final bool understandAi;
  final ValueChanged<bool> onAgreeTerms;
  final ValueChanged<bool> onUnderstandAi;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Clay(
      borderRadius: 20,
      depth: 0.6,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!readToEnd)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
              child: Row(
                children: [
                  const Icon(
                    PhosphorIconsBold.arrowDown,
                    size: 16,
                    color: AppColors.inkSoft,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Scroll to the end of the terms to continue.',
                      style: textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
            ),
          _Check(
            value: agreeTerms,
            enabled: readToEnd,
            onChanged: onAgreeTerms,
            label:
                'I have read and agree to the Terms of Care, including the '
                'privacy notice and crisis alerts to the Guidance Office.',
          ),
          _Check(
            value: understandAi,
            enabled: readToEnd,
            onChanged: onUnderstandAi,
            label:
                'I understand Kai is an AI, not a licensed professional or '
                'an emergency service, and ChatConnect does not diagnose.',
          ),
        ],
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      value: value,
      onChanged: enabled ? (v) => onChanged(v ?? false) : null,
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
      activeColor: AppColors.primary,
      title: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: enabled ? AppColors.ink : AppColors.outline,
        ),
      ),
    );
  }
}

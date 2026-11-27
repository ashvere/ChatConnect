import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../theme/app_colors.dart';
import '../../../widgets/clay.dart';

/// "Get ready" sheet shown before joining a counseling video call: a short
/// checklist and a few reassurances, then the Join button.
class JoinCallSheet extends StatefulWidget {
  const JoinCallSheet({super.key, required this.meetLink, this.opensAt});

  final String meetLink;

  /// When set and still in the future, the sheet is a preview: the Join
  /// button stays off until this time.
  final DateTime? opensAt;

  static Future<void> show(
    BuildContext context,
    String meetLink, {
    DateTime? opensAt,
  }) {
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => JoinCallSheet(meetLink: meetLink, opensAt: opensAt),
    );
  }

  @override
  State<JoinCallSheet> createState() => _JoinCallSheetState();
}

class _JoinCallSheetState extends State<JoinCallSheet> {
  static const _checklist = [
    (
      PhosphorIconsFill.door,
      'A private, quiet spot',
      'Somewhere you can talk freely without being overheard.',
    ),
    (
      PhosphorIconsFill.headphones,
      'Earphones if you have them',
      'Keeps the conversation between you and your counselor.',
    ),
    (
      PhosphorIconsFill.wifiHigh,
      'A steady connection',
      'Wi-Fi works best. Charge your phone if the battery is low.',
    ),
  ];

  final _checked = List<bool>.filled(_checklist.length, false);
  bool _opening = false;

  Future<void> _join() async {
    setState(() => _opening = true);
    HapticFeedback.lightImpact();
    final opened = await launchUrl(
      Uri.parse(widget.meetLink),
      mode: LaunchMode.externalApplication,
    );
    if (!mounted) return;
    if (opened) {
      Navigator.pop(context);
      return;
    }
    setState(() => _opening = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open Google Meet.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final opensAt = widget.opensAt;
    final tooEarly = opensAt != null && DateTime.now().isBefore(opensAt);
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
              Row(
                children: [
                  const ClayIconBadge(
                    icon: PhosphorIconsFill.videoCamera,
                    color: AppColors.clayMint,
                    iconColor: AppColors.clayMintInk,
                    size: 44,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Get ready', style: textTheme.headlineSmall),
                        Text(
                          'A minute now makes the session easier.',
                          style: textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              for (var i = 0; i < _checklist.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _CheckItem(
                    icon: _checklist[i].$1,
                    title: _checklist[i].$2,
                    subtitle: _checklist[i].$3,
                    checked: _checked[i],
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _checked[i] = !_checked[i]);
                    },
                  ),
                ),
              const SizedBox(height: 6),
              Clay(
                color: AppColors.clayLavender,
                borderRadius: 22,
                depth: 0.5,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final line in const [
                      'What you share stays confidential with the '
                          'Guidance Office.',
                      "It's okay to keep your camera off.",
                      "You don't need to prepare anything. Just come as "
                          'you are.',
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(
                                PhosphorIconsFill.heart,
                                size: 14,
                                color: AppColors.clayLavenderInk,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                line,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _opening || tooEarly ? null : _join,
                  icon: const Icon(PhosphorIconsFill.videoCamera),
                  label: Text(
                    tooEarly
                        ? 'Join opens at ${DateFormat.jm().format(opensAt)}'
                        : 'Join Google Meet',
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: Text(
                  'Opens in the Google Meet app or your browser.',
                  style: textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckItem extends StatelessWidget {
  const _CheckItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.checked,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      onTap: onTap,
      child: Clay(
        borderRadius: 20,
        depth: 0.6,
        inset: checked,
        color: checked ? AppColors.clayMint : AppColors.claySurface,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, color: AppColors.inkSoft, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: textTheme.bodyMedium?.copyWith(fontSize: 13),
                  ),
                ],
              ),
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: Icon(
                checked
                    ? PhosphorIconsFill.checkCircle
                    : PhosphorIconsBold.circle,
                key: ValueKey(checked),
                color: checked ? AppColors.clayMintInk : AppColors.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

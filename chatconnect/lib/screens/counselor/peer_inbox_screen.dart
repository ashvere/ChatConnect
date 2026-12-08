import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/student_support_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import 'counselor_widgets.dart';
import 'time_ago.dart';

/// What a Peer Facilitator sees in the portal: only the students who wrote
/// to them. No alerts, records, notes, appointments or reports.
class PeerInboxScreen extends StatelessWidget {
  const PeerInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final support = context.watch<StudentSupportService>();
    final name = context.watch<AuthService>().currentUser?.fullName ?? '';
    final chats = support.peerThreads
        .where((t) => t.peerId == support.me)
        .toList();
    // The approval list loads a moment after sign-in.
    final removed = support.peers.isNotEmpty && !support.amPeer;
    final today = DateUtils.dateOnly(DateTime.now());
    final activeToday = chats
        .where((t) => !t.lastMessageAt.isBefore(today))
        .length;
    final greeting = name.isEmpty || name == 'Peer Facilitator'
        ? 'Welcome back'
        : 'Welcome back, ${name.split(' ').first}';

    return CounselorPage(
      title: 'Chats',
      subtitle: '$greeting · Peer Facilitator',
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                icon: PhosphorIconsFill.chatsCircle,
                tint: AppColors.claySky,
                ink: AppColors.claySkyInk,
                value: '${chats.length}',
                label: chats.length == 1 ? 'Conversation' : 'Conversations',
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _StatTile(
                icon: PhosphorIconsFill.sun,
                tint: AppColors.clayButter,
                ink: AppColors.clayButterInk,
                value: '$activeToday',
                label: 'Active today',
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        _SectionLabel('Your role'),
        const _RoleGuide(),
        const SizedBox(height: 28),
        _SectionLabel('Students who wrote to you'),
        if (removed)
          const _EmptyState(
            icon: PhosphorIconsFill.lockSimple,
            tint: AppColors.clayRose,
            ink: AppColors.clayRoseInk,
            title: 'Access removed',
            text:
                'Your Peer Facilitator access was removed. Contact the '
                'Guidance Office if you think this is a mistake.',
          )
        else if (chats.isEmpty)
          const _EmptyState(
            icon: PhosphorIconsFill.chatsCircle,
            tint: AppColors.claySky,
            ink: AppColors.claySkyInk,
            title: 'No messages yet',
            text:
                'When a student messages you from the ChatConnect app, '
                'the conversation appears here.',
          )
        else
          for (final t in chats)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: GlassCard(
                padding: EdgeInsets.zero,
                child: InkWell(
                  borderRadius: BorderRadius.circular(28),
                  onTap: () => context.go('/peer/${t.id}'),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const ClayIconBadge(
                          icon: PhosphorIconsFill.student,
                          color: AppColors.claySky,
                          iconColor: AppColors.claySkyInk,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.studentName.isEmpty
                                    ? 'Student'
                                    : t.studentName,
                                style: textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                              Text(
                                'Last message ${timeAgo(t.lastMessageAt)}',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.inkSoft,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          PhosphorIconsBold.caretRight,
                          color: AppColors.inkSoft,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
      ),
    ),
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.tint,
    required this.ink,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color tint;
  final Color ink;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          ClayIconBadge(icon: icon, color: tint, iconColor: ink, size: 52),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                Text(
                  label,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.inkSoft,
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

/// Three pastel clay tiles: listen, alert when worried, keep it private.
class _RoleGuide extends StatelessWidget {
  const _RoleGuide();

  static const _items = [
    (
      PhosphorIconsFill.ear,
      AppColors.clayMint,
      AppColors.clayMintInk,
      'Listen',
      'You support as a fellow student, not as a counselor.',
    ),
    (
      PhosphorIconsFill.warningCircle,
      AppColors.clayRose,
      AppColors.clayRoseInk,
      'Alert if worried',
      'Tap the red button in a chat and the Guidance Office reaches out.',
    ),
    (
      PhosphorIconsFill.lockSimple,
      AppColors.clayLavender,
      AppColors.clayLavenderInk,
      'Keep it private',
      'What students share stays between you and them.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget tile((IconData, Color, Color, String, String) item) {
      final (icon, tint, ink, title, text) = item;
      return Clay(
        color: tint,
        borderRadius: 24,
        depth: 0.7,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClayIconBadge(
              icon: icon,
              color: AppColors.claySurface,
              iconColor: ink,
              size: 44,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(
            children: [
              for (final item in _items) ...[
                SizedBox(width: double.infinity, child: tile(item)),
                const SizedBox(height: 12),
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < _items.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(child: tile(_items[i])),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.tint,
    required this.ink,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final Color tint;
  final Color ink;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        children: [
          Clay(
            inset: true,
            color: AppColors.clayWell,
            shape: BoxShape.circle,
            padding: const EdgeInsets.all(14),
            child: ClayIconBadge(
              icon: icon,
              color: tint,
              iconColor: ink,
              size: 64,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.inkSoft),
            ),
          ),
        ],
      ),
    );
  }
}

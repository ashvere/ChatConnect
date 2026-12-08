import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/office.dart';
import '../../services/student_support_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/gradient_background.dart';
import '../counselor/time_ago.dart';

/// Peer Facilitators a student can message, their peer chats, and (for a
/// Peer Facilitator) the students who wrote to them.
class PeersScreen extends StatelessWidget {
  const PeersScreen({super.key});

  Future<void> _open(BuildContext context, PeerFacilitator peer) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      final id = await context.read<StudentSupportService>().openPeerThread(
        peer,
      );
      router.go('/peers/$id');
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't open this chat. Try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<StudentSupportService>();
    final toMe = service.peerThreads
        .where((t) => t.peerId == service.me)
        .toList();

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 10),
      child: Text(
        text,
        style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    );

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 140),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => context.go('/chat'),
                    icon: const Icon(PhosphorIconsBold.arrowLeft),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Peer Facilitators',
                      style: textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GlassCard(
                color: AppColors.clayMint,
                child: Text(
                  'Peer Facilitators are fellow students approved by the '
                  'Guidance Office. They listen, but they are not counselors. '
                  'They can alert the Guidance Office if they are worried '
                  'about your safety.\n\n'
                  'In an emergency, use SOS instead.',
                  style: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
                ),
              ),
              if (service.amPeer) ...[
                label('Students who wrote to you'),
                if (toMe.isEmpty)
                  Text('No messages yet.', style: textTheme.bodyMedium),
                for (final t in toMe)
                  _Tile(
                    title: t.studentName,
                    subtitle: 'Last message ${timeAgo(t.lastMessageAt)}',
                    onTap: () => context.go('/peers/${t.id}'),
                  ),
              ],
              label('Talk to a peer'),
              if (service.directory.isEmpty)
                Text(
                  'No Peer Facilitators are available yet.',
                  style: textTheme.bodyMedium,
                ),
              for (final p in service.directory)
                _Tile(
                  title: p.displayName,
                  subtitle: p.bio.isEmpty ? 'Peer Facilitator' : p.bio,
                  onTap: () => _open(context, p),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.clayMint,
                  child: Icon(
                    PhosphorIconsFill.usersThree,
                    color: AppColors.clayMintInk,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(subtitle, style: textTheme.bodyMedium),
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
    );
  }
}

/// Lets a Peer Facilitator tell the Guidance Office they are worried.
Future<void> escalatePeerChat(BuildContext context, String threadId) async {
  final service = context.read<StudentSupportService>();
  final messenger = ScaffoldMessenger.of(context);
  var note = '';
  final send = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Alert the Guidance Office?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Counselors will see this student\'s name and what you write '
            'here, and will reach out to them.',
          ),
          const SizedBox(height: 12),
          TextField(
            maxLines: 3,
            maxLength: 500,
            onChanged: (v) => note = v,
            decoration: const InputDecoration(
              hintText: 'What are you worried about?',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Send alert'),
        ),
      ],
    ),
  );
  if (send != true) return;
  try {
    await service.peerEscalate(threadId, note);
    messenger.showSnackBar(
      const SnackBar(content: Text('The Guidance Office has been alerted.')),
    );
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          "The alert wasn't sent. Try again, or call the Guidance Office "
          'from the SOS screen.',
        ),
      ),
    );
  }
}

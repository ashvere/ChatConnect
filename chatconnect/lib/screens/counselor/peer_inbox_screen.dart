import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/auth_service.dart';
import '../../services/student_support_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import 'counselor_widgets.dart';
import 'time_ago.dart';

/// What a Peer Facilitator sees in the web app: only the students who wrote
/// to them. No alerts, records, notes, appointments or reports.
class PeerInboxScreen extends StatelessWidget {
  const PeerInboxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final auth = context.watch<AuthService>();
    final support = context.watch<StudentSupportService>();
    final name = auth.currentUser?.fullName ?? '';
    final chats = support.peerThreads
        .where((t) => t.peerId == support.me)
        .toList();
    // The approval list loads a moment after sign-in.
    final removed = support.peers.isNotEmpty && !support.amPeer;

    return CounselorPage(
      title: 'Chats',
      subtitle: name.isEmpty ? 'Peer Facilitator' : '$name · Peer Facilitator',
      children: [
        GlassCard(
          color: AppColors.clayMint,
          child: Text(
            'You listen as a fellow student, not as a counselor. If you '
            'are worried about a student\'s safety, open the chat and tap '
            'the red alert button: the Guidance Office will reach out to '
            'them. Keep what students tell you private.',
            style: textTheme.bodyMedium?.copyWith(color: AppColors.ink),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Students who wrote to you',
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        if (removed)
          const CounselorEmptyCard(
            text:
                'Your Peer Facilitator access was removed. Contact the '
                'Guidance Office if you think this is a mistake.',
          )
        else if (chats.isEmpty)
          const CounselorEmptyCard(text: 'No messages yet.'),
        if (!removed)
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
                        const CircleAvatar(
                          backgroundColor: AppColors.claySky,
                          child: Icon(
                            PhosphorIconsFill.student,
                            color: AppColors.claySkyInk,
                          ),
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
                                ),
                              ),
                              Text(
                                'Last message ${timeAgo(t.lastMessageAt)}',
                                style: textTheme.bodyMedium,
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

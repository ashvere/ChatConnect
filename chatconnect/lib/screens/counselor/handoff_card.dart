import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/office.dart';
import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import 'counselor_widgets.dart';
import 'time_ago.dart';

/// A student who pressed "Talk to a human" in Kai chat.
class HandoffCard extends StatelessWidget {
  const HandoffCard({super.key, required this.request});

  final HandoffRequest request;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final office = context.read<OfficeService>();
    service.ensureProfiles([request.studentId, ?request.acceptedBy]);
    return GlassCard(
      color: request.isOpen ? AppColors.clayMint : AppColors.claySurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  service.studentName(request.studentId),
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(timeAgo(request.createdAt), style: textTheme.labelMedium),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            request.isOpen
                ? 'Asked to talk to a human. Kai is paused for them.'
                : 'With ${request.acceptedBy == office.me ? 'you' : service.personName(request.acceptedBy)}. Kai is paused for them.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (request.isOpen)
                CounselorActionButton(
                  icon: PhosphorIconsBold.check,
                  label: 'Accept & chat',
                  primary: true,
                  onTap: () => runCounselorAction(context, () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final got = await office.acceptHandoff(request.id);
                    if (!got) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Another counselor took this, or the student '
                            'went back to Kai.',
                          ),
                        ),
                      );
                    } else if (context.mounted) {
                      await openStudentChat(context, request.studentId);
                    }
                  }),
                )
              else
                CounselorActionButton(
                  icon: PhosphorIconsFill.chatCircle,
                  label: 'Open chat',
                  onTap: () => openStudentChat(context, request.studentId),
                ),
              if (request.isAccepted)
                CounselorActionButton(
                  icon: PhosphorIconsFill.checkCircle,
                  label: 'Done, let Kai resume',
                  onTap: () => runCounselorAction(
                    context,
                    () => office.closeHandoff(request.id),
                  ),
                ),
              CounselorActionButton(
                icon: PhosphorIconsFill.user,
                label: 'Profile',
                onTap: () =>
                    context.go('/counselor/students/${request.studentId}'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../services/student_support_service.dart';
import '../../theme/app_colors.dart';
import 'widgets/sos_overlay.dart';

/// Above the student's Guidance Office chat: out-of-office notice and the
/// state of a "Talk to a human" request. Hidden when there's neither.
class OfficeNotice extends StatelessWidget {
  const OfficeNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final support = context.watch<StudentSupportService>();
    final office = support.office;
    final away = office.isAway(DateTime.now());
    final handoff = support.handoff;
    if (!away && handoff == null) return const SizedBox.shrink();

    final until = office.until;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: away ? AppColors.clayButter : AppColors.verifiedContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (away)
            Text(
              until == null
                  ? 'The Guidance Office is away right now. Replies may take '
                        'longer.'
                  : 'The Guidance Office is away until '
                        '${DateFormat('MMM d, h:mm a').format(until)}.',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          if (handoff != null)
            Text(
              handoff.isAccepted
                  ? 'A counselor has joined. Kai is paused.'
                  : 'You asked for a human. A counselor will reply here. Kai '
                        'is paused.',
              style: const TextStyle(color: AppColors.ink),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () =>
                  SosOverlay.show(context, onConnectCounselor: () {}),
              child: const Text(
                'Need help now? Open SOS',
                style: TextStyle(color: AppColors.error),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

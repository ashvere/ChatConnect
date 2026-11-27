import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../models/appointment.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/clay.dart';
import 'join_call_sheet.dart';

/// Session timing rules shared by the appointment screen.
extension AppointmentSession on Appointment {
  /// Matches the Meet length the counselor app books (MeetScheduler).
  static const length = Duration(minutes: 45);

  /// Join opens a little early so the student can settle in.
  static const joinEarly = Duration(minutes: 10);

  DateTime get start => preferredDate;
  DateTime get end => preferredDate.add(length);
  DateTime get joinOpensAt => preferredDate.subtract(joinEarly);

  bool get isVideoReady =>
      status == AppointmentStatus.confirmed && meetLink != null;

  bool isOver(DateTime now) => now.isAfter(end);
  bool canJoin(DateTime now) =>
      isVideoReady && !now.isBefore(joinOpensAt) && !isOver(now);
  bool isLive(DateTime now) => !now.isBefore(start) && !isOver(now);
}

/// The student's next confirmed video session: a live countdown and a Join
/// button that opens [AppointmentSession.joinEarly] before the start.
class NextSessionCard extends StatefulWidget {
  const NextSessionCard({super.key, required this.appointment});

  final Appointment appointment;

  @override
  State<NextSessionCard> createState() => _NextSessionCardState();
}

class _NextSessionCardState extends State<NextSessionCard>
    with SingleTickerProviderStateMixin {
  late final Timer _ticker;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    _pulse.dispose();
    super.dispose();
  }

  String _countdown(Duration d) {
    if (d.inDays >= 1) {
      final days = d.inDays;
      return 'in $days day${days == 1 ? '' : 's'}';
    }
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h == 0) return 'in ${m < 1 ? 1 : m} min';
    return m == 0 ? 'in $h h' : 'in $h h $m min';
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.appointment;
    final textTheme = Theme.of(context).textTheme;
    final canJoin = a.canJoin(_now);
    final live = a.isLive(_now);

    if (canJoin && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!canJoin && _pulse.isAnimating) {
      _pulse.stop();
    }

    final String headline;
    if (live) {
      headline = 'Your session is happening now';
    } else if (canJoin) {
      headline = 'Starting ${_countdown(a.start.difference(_now))}';
    } else {
      headline = 'Starts ${_countdown(a.start.difference(_now))}';
    }

    return Clay(
      color: AppColors.clayMint,
      borderRadius: 30,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const ClayIconBadge(
                icon: PhosphorIconsFill.videoCamera,
                color: AppColors.claySurface,
                iconColor: AppColors.clayMintInk,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NEXT SESSION',
                      style: textTheme.labelMedium?.copyWith(
                        letterSpacing: 1.5,
                        color: AppColors.clayMintInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      headline,
                      style: textTheme.headlineSmall?.copyWith(fontSize: 19),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Clay(
            color: AppColors.claySurface,
            borderRadius: 20,
            depth: 0.5,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                _InfoLine(
                  icon: PhosphorIconsFill.calendarBlank,
                  text: DateFormat('EEE, MMM d').format(a.start),
                ),
                _InfoLine(
                  icon: PhosphorIconsFill.clock,
                  text:
                      '${DateFormat.jm().format(a.start)} – '
                      '${DateFormat.jm().format(a.end)} · Google Meet',
                ),
                const _InfoLine(
                  icon: PhosphorIconsFill.sealCheck,
                  text: 'With the WVSU Guidance Office',
                ),
              ],
            ),
          ),
          if (a.counselorNote != null) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    PhosphorIconsFill.chatCircleText,
                    size: 16,
                    color: AppColors.clayMintInk,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '"${a.counselorNote}"',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.ink,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) => Transform.scale(
              scale: canJoin ? 1 + 0.025 * _pulse.value : 1,
              child: child,
            ),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: canJoin
                    ? () => JoinCallSheet.show(context, a.meetLink!)
                    : null,
                icon: const Icon(PhosphorIconsFill.videoCamera),
                label: Text(
                  canJoin
                      ? 'Join video call'
                      : 'Join opens at ${DateFormat.jm().format(a.joinOpensAt)}',
                ),
              ),
            ),
          ),
          if (!canJoin) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => JoinCallSheet.show(
                  context,
                  a.meetLink!,
                  opensAt: a.joinOpensAt,
                ),
                icon: const Icon(PhosphorIconsBold.listChecks, size: 16),
                label: const Text('How to get ready'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.inkSoft),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

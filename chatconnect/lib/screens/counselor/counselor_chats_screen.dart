import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/clay.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import '../../widgets/gradient_background.dart';
import 'sensitive_text.dart';
import 'time_ago.dart';

/// All student chat threads, newest activity first.
class CounselorChatsScreen extends StatefulWidget {
  const CounselorChatsScreen({super.key});

  @override
  State<CounselorChatsScreen> createState() => _CounselorChatsScreenState();
}

class _CounselorChatsScreenState extends State<CounselorChatsScreen> {
  String _query = '';
  bool _awaitingOnly = false;
  bool _mineOnly = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final office = context.watch<OfficeService>();
    final q = _query.trim().toLowerCase();
    final threads = service.threads.where((t) {
      if (_awaitingOnly && !t.awaitingCounselor) return false;
      if (_mineOnly && office.assignedTo(t.studentId) != office.me) {
        return false;
      }
      return q.isEmpty ||
          service.studentName(t.studentId).toLowerCase().contains(q) ||
          (service.student(t.studentId)?.studentId ?? '')
              .toLowerCase()
              .contains(q) ||
          (t.lastMessagePreview ?? '').toLowerCase().contains(q);
    }).toList();
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              Text('Student chats', style: textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                service.threadsAwaitingReply > 0
                    ? '${service.unreadThreads} unread · '
                          '${service.threadsAwaitingReply} waiting for a reply'
                    : 'All caught up',
                style: textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search name, school ID or last message',
                  prefixIcon: Icon(PhosphorIconsBold.magnifyingGlass, size: 18),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GlassChip(
                    label: 'Waiting for a reply',
                    selected: _awaitingOnly,
                    onTap: () => setState(() => _awaitingOnly = !_awaitingOnly),
                  ),
                  GlassChip(
                    label: 'My students',
                    selected: _mineOnly,
                    onTap: () => setState(() => _mineOnly = !_mineOnly),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (threads.isEmpty && service.threads.isNotEmpty)
                GlassCard(
                  child: Text(
                    'No conversations match.',
                    style: textTheme.bodyMedium,
                  ),
                ),
              if (service.threads.isEmpty)
                GlassCard(
                  child: Text(
                    'No conversations yet. Students appear here once they '
                    'message the Guidance Office, or when you message them '
                    'from an alert or appointment.',
                    style: textTheme.bodyMedium,
                  ),
                ),
              for (final t in threads)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassCard(
                    padding: EdgeInsets.zero,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(28),
                      onTap: () => context.go(
                        '/counselor/chats/${t.id}?student=${t.studentId}',
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Clay(
                              shape: BoxShape.circle,
                              depth: 0.5,
                              color: AppColors.clayLavender,
                              padding: const EdgeInsets.all(12),
                              child: const Icon(
                                PhosphorIconsFill.student,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    service.studentName(t.studentId),
                                    style: textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  SensitiveText(
                                    t.lastMessagePreview ?? 'No messages yet',
                                    maxLines: 1,
                                    style: textTheme.bodyMedium?.copyWith(
                                      fontWeight: t.unread
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  timeAgo(t.lastMessageAt),
                                  style: textTheme.labelMedium,
                                ),
                                const SizedBox(height: 6),
                                if (t.unread)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.tertiary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: const Text(
                                      'Unread',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  )
                                else if (t.awaitingCounselor)
                                  Text(
                                    'Waiting for a reply',
                                    style: textTheme.labelMedium,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

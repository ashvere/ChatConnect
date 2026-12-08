import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../services/counselor_service.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import 'counselor_widgets.dart';

enum _Filter { all, mine, peers, deletion }

/// Every student account, with search.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  String _query = '';
  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    // New sign-ups since the app opened.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<CounselorService>().refreshRoster();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final service = context.watch<CounselorService>();
    final office = context.watch<OfficeService>();
    final q = _query.trim().toLowerCase();
    final students = service.roster.where((s) {
      final shown = switch (_filter) {
        _Filter.all => true,
        _Filter.mine => office.assignedTo(s.id) == office.me,
        _Filter.peers => office.peer(s.id)?.active ?? false,
        _Filter.deletion => office.deletionRequests.containsKey(s.id),
      };
      return shown &&
          (q.isEmpty ||
              [
                s.fullName,
                s.studentId,
                s.course,
                s.email,
                for (final f in office.flagsOf(s.id)) f.label,
              ].any((f) => f.toLowerCase().contains(q)));
    }).toList();

    Widget chip(String label, IconData icon, _Filter value) => GlassChip(
      label: label,
      icon: icon,
      selected: _filter == value,
      onTap: () => setState(() => _filter = value),
    );

    return CounselorPage(
      title: 'Students',
      subtitle: '${service.roster.length} student accounts',
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Search name, school ID, course, email or flag',
            prefixIcon: Icon(PhosphorIconsBold.magnifyingGlass, size: 18),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip('All', PhosphorIconsFill.users, _Filter.all),
            chip('My students', PhosphorIconsFill.userCheck, _Filter.mine),
            chip(
              'Peer Facilitators',
              PhosphorIconsFill.usersThree,
              _Filter.peers,
            ),
            chip(
              'Asked for deletion (${office.deletionRequests.length})',
              PhosphorIconsFill.trash,
              _Filter.deletion,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (students.isEmpty)
          const CounselorEmptyCard(text: 'No students found.'),
        for (final s in students)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassCard(
              padding: EdgeInsets.zero,
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: () => context.go('/counselor/students/${s.id}'),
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
                              s.fullName.isEmpty ? 'Student' : s.fullName,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              [
                                s.studentId,
                                s.course,
                                office.yearOf(s.id),
                                for (final f in office.flagsOf(s.id)) f.label,
                              ].where((x) => x.isNotEmpty).join(' · '),
                              style: textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                      if (service.openAlerts.any((a) => a.studentId == s.id))
                        const Tooltip(
                          message: 'Open crisis alert',
                          child: Icon(
                            PhosphorIconsFill.warningCircle,
                            color: AppColors.error,
                          ),
                        ),
                      const SizedBox(width: 8),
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

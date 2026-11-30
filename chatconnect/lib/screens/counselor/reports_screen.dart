import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/appointment.dart';
import '../../models/crisis_alert.dart';
import '../../services/office_report.dart';
import '../../services/office_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import 'counselor_widgets.dart';

/// Totals for the Guidance Office. No student names.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _months = 3;
  late Future<OfficeReport> _report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTime get _from {
    final now = DateTime.now();
    return DateTime(now.year, now.month - (_months - 1));
  }

  void _load() => _report = context.read<OfficeService>().report(
    _from,
    DateTime.now().add(const Duration(minutes: 1)),
  );

  static String _wait(Duration? d) {
    if (d == null) return 'No data';
    if (d.inMinutes < 1) return 'Under 1 min';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    if (d.inHours < 24) return '${d.inHours} h ${d.inMinutes % 60} min';
    return '${d.inDays} d ${d.inHours % 24} h';
  }

  @override
  Widget build(BuildContext context) {
    return CounselorPage(
      title: 'Reports',
      subtitle:
          'Since ${DateFormat('MMMM y').format(_from)}. No student names.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (n, label) in const [
              (1, 'This month'),
              (3, '3 months'),
              (6, '6 months'),
              (12, '12 months'),
            ])
              GlassChip(
                label: label,
                selected: _months == n,
                onTap: () => setState(() {
                  _months = n;
                  _load();
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FutureBuilder<OfficeReport>(
          future: _report,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              return GlassCard(
                child: Row(
                  children: [
                    const Expanded(child: Text("Couldn't load the report.")),
                    TextButton(
                      onPressed: () => setState(_load),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              );
            }
            final r = snap.data!;
            return Column(
              children: [
                _Section(
                  title: 'Crisis alerts',
                  children: [
                    _Line('Total', '${r.alertsTotal}'),
                    _Line(
                      'Median time to first response',
                      _wait(r.medianResponse),
                    ),
                    _Line('Nobody has responded yet', '${r.alertsUnanswered}'),
                    for (final s in CrisisSource.values)
                      _Line(switch (s) {
                        CrisisSource.keyword => 'From crisis keywords',
                        CrisisSource.ai => 'Flagged by Kai',
                        CrisisSource.peer => 'From Peer Facilitators',
                      }, '${r.alertsBySource[s]}'),
                  ],
                ),
                _Section(
                  title: 'Appointment requests',
                  children: [
                    _Line('Total', '${r.appointmentsTotal}'),
                    for (final t in AppointmentType.values)
                      _Line(t.label, '${r.byType[t]}'),
                    const Divider(height: 24),
                    for (final s in AppointmentStatus.values)
                      _Line(s.label, '${r.byStatus[s]}'),
                    const Divider(height: 24),
                    for (final o in AppointmentOutcome.values)
                      _Line(o.label, '${r.byOutcome[o]}'),
                  ],
                ),
                _Section(
                  title: 'By month',
                  children: [
                    for (final e in r.byMonth.entries)
                      _Line(
                        DateFormat('MMMM y').format(e.key),
                        '${e.value.$1} requests · ${e.value.$2} alerts',
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ],
    ),
  );
}

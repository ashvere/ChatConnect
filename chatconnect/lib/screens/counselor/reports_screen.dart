import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:provider/provider.dart';

import '../../models/appointment.dart';
import '../../models/crisis_alert.dart';
import '../../services/office_report.dart';
import '../../services/file_saver.dart';
import '../../services/office_service.dart';
import '../../services/report_export.dart';
import '../../theme/app_colors.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/glass_chip.dart';
import 'counselor_widgets.dart';
import 'report_charts.dart';

/// Totals for the Guidance Office, as charts or a table. No student names.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _months = 3;
  bool _table = false;

  /// Kept on screen, faded, while another period loads.
  OfficeReport? _last;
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

  static String _wait(Duration? d) => reportWait(d);

  String get _period =>
      '${DateFormat('MMMM y').format(_from)} – '
      '${DateFormat('MMMM d, y').format(DateTime.now())}';

  Future<void> _export(bool pdf) async {
    final r = _last;
    final messenger = ScaffoldMessenger.of(context);
    if (r == null) return;
    try {
      final bytes = pdf ? await reportPdf(r, _period) : reportXlsx(r, _period);
      final name =
          'guidance-report-${DateFormat('yyyy-MM-dd').format(DateTime.now())}';
      saveFile(
        bytes,
        pdf ? '$name.pdf' : '$name.xlsx',
        pdf
            ? 'application/pdf'
            : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      showDone(messenger, 'Report downloaded');
    } catch (e) {
      debugPrint('Report export failed: $e');
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't create the file. Try again.")),
      );
    }
  }

  static String _sourceLabel(CrisisSource s) => switch (s) {
    CrisisSource.keyword => 'Crisis keywords',
    CrisisSource.ai => 'Flagged by Kai',
    CrisisSource.peer => 'From Peer Facilitators',
  };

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
            GlassChip(
              label: _table ? 'Show charts' : 'Show as table',
              icon: _table
                  ? PhosphorIconsFill.chartBar
                  : PhosphorIconsFill.table,
              onTap: () => setState(() => _table = !_table),
            ),
            GlassChip(
              label: 'Download PDF',
              icon: PhosphorIconsFill.filePdf,
              onTap: () => _export(true),
            ),
            GlassChip(
              label: 'Download Excel',
              icon: PhosphorIconsFill.fileXls,
              onTap: () => _export(false),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FutureBuilder<OfficeReport>(
          future: _report,
          builder: (context, snap) {
            final loading = snap.connectionState != ConnectionState.done;
            if (!loading && snap.hasError) {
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
            if (!loading) _last = snap.data;
            final r = _last;
            if (r == null) {
              return const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return Opacity(
              opacity: loading ? 0.5 : 1,
              child: _table ? _tableView(r) : _chartView(r),
            );
          },
        ),
      ],
    );
  }

  Widget _chartView(OfficeReport r) {
    final tiles = [
      ReportTile(label: 'Sessions held', value: '${r.sessionsHeld}'),
      ReportTile(
        label: 'Appointment requests',
        value: '${r.appointmentsTotal}',
      ),
      ReportTile(label: 'Crisis alerts', value: '${r.alertsTotal}'),
      ReportTile(label: 'Crisis interventions', value: '${r.interventions}'),
      ReportTile(
        label: 'Median time to first response',
        value: _wait(r.medianResponse),
      ),
      ReportTile(
        label: 'Alerts nobody has responded to',
        value: '${r.alertsUnanswered}',
        warn: r.alertsUnanswered > 0,
      ),
    ];
    Widget bars(
      String title,
      String unit,
      Color color,
      Map<String, int> data,
    ) => _Section(
      title: title,
      children: [ReportBars(color: color, unit: unit, data: data)],
    );
    final charts = [
      bars('Common issues', 'session', reportRequestColor, r.byIssue),
      bars('Requests by type', 'request', reportRequestColor, {
        for (final t in AppointmentType.values) t.label: r.byType[t]!,
      }),
      bars('Requests by status', 'request', reportRequestColor, {
        for (final s in AppointmentStatus.values) s.label: r.byStatus[s]!,
      }),
      bars('How sessions went', 'session', reportRequestColor, {
        for (final o in AppointmentOutcome.values) o.label: r.byOutcome[o]!,
      }),
      bars('Crisis alerts by source', 'alert', reportAlertColor, {
        for (final s in CrisisSource.values)
          _sourceLabel(s): r.alertsBySource[s]!,
      }),
    ];
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          _grid(tiles, box.maxWidth >= 620 ? 3 : 2, gap: 12),
          const SizedBox(height: 14),
          _Section(
            title: 'Requests and alerts by month',
            children: [MonthlyChart(data: r.byMonth)],
          ),
          const SizedBox(height: 14),
          _grid(charts, box.maxWidth >= 760 ? 2 : 1, gap: 14),
        ],
      ),
    );
  }

  /// Equal-height rows of [columns].
  Widget _grid(List<Widget> items, int columns, {required double gap}) =>
      Column(
        children: [
          for (var i = 0; i < items.length; i += columns)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < columns; c++) ...[
                      if (c > 0) SizedBox(width: gap),
                      Expanded(
                        child: i + c < items.length
                            ? items[i + c]
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );

  Widget _tableView(OfficeReport r) => Column(
    children: [
      for (final (title, rows) in reportSections(r)) ...[
        _Section(
          title: title,
          children: [
            if (rows.isEmpty) const Text('Nothing in this period.'),
            for (final (a, b) in rows) _Line(a, b),
          ],
        ),
        const SizedBox(height: 14),
      ],
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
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

import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/appointment.dart';
import '../models/crisis_alert.dart';
import 'office_report.dart';

/// A titled block of rows in an exported report.
typedef ReportSection = (String title, List<(String, String)> rows);

/// Issue counts under this are exported as "Fewer than 5": outside the
/// office, a count of one or two could point to a particular student.
const minIssueCount = 5;

String reportWait(Duration? d) {
  if (d == null) return 'No data';
  if (d.inMinutes < 1) return 'Under 1 min';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h ${d.inMinutes % 60} min';
  return '${d.inDays} d ${d.inHours % 24} h';
}

List<ReportSection> reportSections(OfficeReport r) => [
  (
    'Summary',
    [
      ('Sessions held', '${r.sessionsHeld}'),
      ('Appointment requests', '${r.appointmentsTotal}'),
      ('Crisis alerts', '${r.alertsTotal}'),
      ('Crisis interventions', '${r.interventions}'),
      ('Median time to first response', reportWait(r.medianResponse)),
      ('Alerts nobody has responded to', '${r.alertsUnanswered}'),
    ],
  ),
  (
    'Requests by type',
    [for (final t in AppointmentType.values) (t.label, '${r.byType[t]}')],
  ),
  (
    'Requests by status',
    [for (final s in AppointmentStatus.values) (s.label, '${r.byStatus[s]}')],
  ),
  (
    'How sessions went',
    [for (final o in AppointmentOutcome.values) (o.label, '${r.byOutcome[o]}')],
  ),
  (
    'Common issues',
    [
      for (final e in r.byIssue.entries)
        (e.key, e.value < minIssueCount ? 'Fewer than 5' : '${e.value}'),
    ],
  ),
  (
    'Crisis alerts by source',
    [
      for (final s in CrisisSource.values)
        (
          switch (s) {
            CrisisSource.keyword => 'Crisis keywords',
            CrisisSource.ai => 'Flagged by Kai',
            CrisisSource.peer => 'From Peer Facilitators',
          },
          '${r.alertsBySource[s]}',
        ),
    ],
  ),
  (
    'By month',
    [
      for (final e in r.byMonth.entries)
        (
          DateFormat('MMMM y').format(e.key),
          '${e.value.$1} requests, ${e.value.$2} alerts',
        ),
    ],
  ),
];

Uint8List reportXlsx(OfficeReport r, String period) {
  final book = xl.Excel.createExcel();
  final name = book.getDefaultSheet()!;
  final sheet = book[name];
  sheet.setColumnWidth(0, 36);
  sheet.setColumnWidth(1, 28);
  final bold = xl.CellStyle(bold: true);
  void row(String a, [String? b, bool strong = false]) {
    final i = sheet.maxRows;
    final num = int.tryParse(b ?? '');
    sheet.appendRow([
      xl.TextCellValue(a),
      if (b != null) num == null ? xl.TextCellValue(b) : xl.IntCellValue(num),
    ]);
    if (strong) {
      sheet
              .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: i))
              .cellStyle =
          bold;
    }
  }

  row('WVSU Guidance Office report', null, true);
  row(period);
  for (final (title, rows) in reportSections(r)) {
    row('');
    row(title, null, true);
    if (rows.isEmpty) row('Nothing in this period');
    for (final (a, b) in rows) {
      row(a, b);
    }
  }
  return Uint8List.fromList(book.encode()!);
}

Future<Uint8List> reportPdf(OfficeReport r, String period) {
  final doc = pw.Document(title: 'WVSU Guidance Office report');
  // The built-in PDF font has no en dash.
  final cleanPeriod = period.replaceAll('–', '-');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        pw.Text(
          'WVSU Guidance Office report',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text('$cleanPeriod. No student names.'),
        for (final (title, rows) in reportSections(r)) ...[
          pw.SizedBox(height: 16),
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          if (rows.isEmpty) pw.Text('Nothing in this period'),
          for (final (a, b) in rows)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [pw.Text(a), pw.Text(b)],
              ),
            ),
        ],
      ],
    ),
  );
  return doc.save();
}

import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/models.dart';
import '../utils/time.dart';
import 'report_data.dart';

/// The built-in PDF fonts only cover Latin-1, so swap typographic characters for plain ones.
String _t(String s) => s
    .replaceAll(' · ', ', ')
    .replaceAll('·', ',')
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('’', "'")
    .replaceAll('‘', "'")
    .replaceAll('“', '"')
    .replaceAll('”', '"');

const _days = kDays;
final _grey = PdfColor.fromHex('#667085');
final _line = PdfColor.fromHex('#D0D5DD');
final _conflict = PdfColor.fromHex('#FDECEA');
final _slot = PdfColor.fromHex('#EAF0FF');

Future<Uint8List> buildReportPdf(ReportData r, PdfPageFormat format) {
  final doc = pw.Document(title: r.title, author: r.school.isEmpty ? 'Class Scheduling System' : r.school);
  const base = pw.TextStyle(fontSize: 9);

  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(28),
      theme: pw.ThemeData.withFont().copyWith(defaultTextStyle: base),
      footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Generated ${DateFormat('MMM d, yyyy h:mm a').format(r.generated)}',
            style: pw.TextStyle(fontSize: 7, color: _grey)),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: pw.TextStyle(fontSize: 7, color: _grey)),
      ]),
      build: (ctx) => [
        _header(r),
        pw.SizedBox(height: 10),
        pw.Wrap(spacing: 18, runSpacing: 4, children: [
          for (final (k, v) in r.meta)
            pw.RichText(
              text: pw.TextSpan(children: [
                pw.TextSpan(text: '${_t(k)}: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.TextSpan(text: _t(v)),
              ]),
            ),
        ]),
        pw.SizedBox(height: 12),
        if (r.rows.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 30),
            child: pw.Center(
              child: pw.Text(r.type == ReportType.student ? 'No classes picked yet.' : 'No classes scheduled.',
                  style: pw.TextStyle(color: _grey)),
            ),
          )
        else ...[
          if (r.showTimetable) ...[
            _sectionTitle('Weekly timetable'),
            _timetable(r),
            pw.SizedBox(height: 14),
          ],
          _sectionTitle('Class list'),
          _classTable(r),
          if (r.conflictNote case final note?)
            pw.Container(
              margin: const pw.EdgeInsets.only(top: 10),
              padding: const pw.EdgeInsets.all(8),
              color: _conflict,
              child: pw.Text(_t(note)),
            ),
        ],
        if (r.showSignatures)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 44),
            child: pw.Row(children: [
              for (final label in ['Prepared by', 'Approved by']) ...[
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.only(top: 4),
                    decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide())),
                    child: pw.Center(child: pw.Text(label)),
                  ),
                ),
                if (label == 'Prepared by') pw.SizedBox(width: 60),
              ],
            ]),
          ),
      ],
    ),
  );
  return doc.save();
}

pw.Widget _header(ReportData r) => pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(width: 1.5))),
      child: pw.Column(children: [
        pw.Text(_t(r.school.isEmpty ? 'CLASS SCHEDULING SYSTEM' : r.school.toUpperCase()),
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
        if (r.schoolYear.isNotEmpty) pw.Text(_t(r.schoolYear), style: pw.TextStyle(color: _grey)),
        pw.SizedBox(height: 4),
        pw.Text(_t(r.title), style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text(_t(r.subjectLine), style: const pw.TextStyle(fontSize: 11)),
      ]),
    );

pw.Widget _sectionTitle(String text) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Text(text.toUpperCase(),
          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _grey, letterSpacing: .8)),
    );

pw.Widget _timetable(ReportData r) {
  return pw.Table(
    border: pw.TableBorder.all(color: _line, width: .6),
    columnWidths: {for (var i = 0; i < _days.length; i++) i: const pw.FlexColumnWidth()},
    children: [
      pw.TableRow(
        decoration: pw.BoxDecoration(color: PdfColor.fromHex('#F2F4F7')),
        children: [
          for (final d in _days)
            pw.Padding(
              padding: const pw.EdgeInsets.all(4),
              child: pw.Center(child: pw.Text(d.toUpperCase(), style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold))),
            ),
        ],
      ),
      pw.TableRow(children: [
        for (final d in _days)
          pw.Padding(
            padding: const pw.EdgeInsets.all(3),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              for (final s in r.rows.where((x) => x.day == d)) _slotBox(r, s),
              if (!r.rows.any((x) => x.day == d))
                pw.Padding(padding: const pw.EdgeInsets.all(8), child: pw.Center(child: pw.Text('-'))),
            ]),
          ),
      ]),
    ],
  );
}

pw.Widget _slotBox(ReportData r, ScheduleEntry s) => pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 3),
      padding: const pw.EdgeInsets.all(4),
      decoration: pw.BoxDecoration(
        color: s.hasConflict ? _conflict : _slot,
        border: pw.Border(left: pw.BorderSide(color: s.hasConflict ? PdfColors.red : PdfColors.blue, width: 2)),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(_t(fmtRange(s.startTime, s.endTime)), style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
        pw.Text(_t('${s.subjectCode} ${s.subjectName}'), style: const pw.TextStyle(fontSize: 7)),
        pw.Text(_t(r.slotDetail(s)), style: pw.TextStyle(fontSize: 6.5, color: _grey)),
      ]),
    );

pw.Widget _classTable(ReportData r) {
  final withConflict = r.hasConflicts;
  final headers = [
    'Day', 'Start Time', 'End Time', 'Subject Code', 'Subject Name',
    'Instructor', 'Room No.', 'Section',
    if (withConflict) 'Conflict',
  ];
  final data = [
    for (final s in r.rows)
      [
        s.day, fmtTime(s.startTime), fmtTime(s.endTime), s.subjectCode, s.subjectName,
        s.teacherName, s.roomNumber, s.sectionLabel,
        if (withConflict) s.conflicts.map((c) => c.label).join(', '),
      ].map(_t).toList(),
  ];
  return pw.TableHelper.fromTextArray(
    headers: headers,
    data: data,
    headerCount: 1,
    border: pw.TableBorder.all(color: _line, width: .6),
    headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
    headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#F2F4F7')),
    cellStyle: const pw.TextStyle(fontSize: 8),
    cellAlignment: pw.Alignment.centerLeft,
    cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
    cellDecoration: (index, value, rowNum) {
      // rowNum counts the header row as 0.
      final i = rowNum - 1;
      return pw.BoxDecoration(color: i >= 0 && i < r.rows.length && r.rows[i].hasConflict ? _conflict : null);
    },
  );
}

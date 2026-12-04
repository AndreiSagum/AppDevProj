import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'report_data.dart';
import 'report_pdf.dart';

/// On-screen preview of the printable PDF, with Print and Save/Share buttons.
class ReportPdfView extends StatelessWidget {
  const ReportPdfView({super.key, required this.data});
  final ReportData data;

  @override
  Widget build(BuildContext context) {
    return PdfPreview(
      build: (format) => buildReportPdf(data, format),
      initialPageFormat: PdfPageFormat.a4.landscape,
      canChangePageFormat: false,
      canChangeOrientation: false,
      canDebug: false,
      pdfFileName: '${data.title} - ${data.subjectLine}.pdf'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_'),
      loadingWidget: const Center(child: CircularProgressIndicator()),
    );
  }
}

Future<void> showReportPreview(BuildContext context, ReportData data) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
          child: Row(children: [
            Expanded(child: Text(data.title, style: Theme.of(context).textTheme.titleLarge)),
            IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
          ]),
        ),
        const Divider(height: 1),
        Expanded(child: ReportPdfView(data: data)),
      ]),
    ),
  );
}

import 'package:class_scheduling/data/backend.dart';
import 'package:class_scheduling/data/models.dart';
import 'package:class_scheduling/data/repository.dart';
import 'package:class_scheduling/reports/report_data.dart';
import 'package:class_scheduling/reports/report_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

void main() {
  test('every report type renders to a PDF', () async {
    final repo = Repository(MemoryBackend());
    await repo.seedIfEmpty(withPeople: true);

    final teacher = (await repo.teachers()).firstWhere((t) => t.name == 'Lea Ramirez'); // has a conflict
    final room = (await repo.rooms()).first;
    final section = (await repo.sections()).first;
    final student = (await repo.students()).first;
    final all = await repo.searchSchedules(const ScheduleFilter());

    final reports = [
      ReportData.forEntity(
        type: ReportType.teacher,
        entity: teacher,
        rows: await repo.searchSchedules(ScheduleFilter(teacherId: teacher.id)),
        school: 'College of Computer Studies',
        schoolYear: '1st Semester, S.Y. 2026–2027',
      ),
      ReportData.forEntity(type: ReportType.room, entity: room, rows: await repo.searchSchedules(ScheduleFilter(roomId: room.id))),
      ReportData.forEntity(
          type: ReportType.section, entity: section, rows: await repo.searchSchedules(ScheduleFilter(sectionId: section.id))),
      ReportData.forEntity(type: ReportType.student, entity: student, rows: (await repo.studentSchedule(student.id)).meetings),
      ReportData.forEntity(type: ReportType.master, entity: null, rows: all),
      ReportData.scheduleList(all.take(5).toList(), filterSummary: 'Search: “CC 101”'),
    ];
    expect(reports.first.hasConflicts, isTrue);

    for (final r in reports) {
      final bytes = await buildReportPdf(r, PdfPageFormat.a4.landscape);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-', reason: r.title);
    }
  });
}

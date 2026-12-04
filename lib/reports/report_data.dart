import '../data/models.dart';
import '../utils/time.dart';

enum ReportType {
  teacher('Instructor Schedule Report', 'Instructor'),
  room('Room Schedule Report', 'Room'),
  section('Section Schedule Report', 'Section'),
  student('Student Schedule Report', 'Student'),
  master('Printable Master Schedule', 'All classes');

  const ReportType(this.title, this.pickLabel);
  final String title;
  final String pickLabel;
}

/// Everything a printable report shows. Built once, rendered to PDF by report_pdf.dart.
class ReportData {
  ReportData({
    required this.type,
    required this.title,
    required this.subjectLine,
    required this.meta,
    required this.rows,
    this.school = '',
    this.schoolYear = '',
    this.showTimetable = true,
    this.showSignatures = true,
  }) : generated = DateTime.now();

  final ReportType type;
  final String title;
  final String subjectLine;
  final List<(String, String)> meta;
  final List<ScheduleEntry> rows;
  final String school;
  final String schoolYear;
  final bool showTimetable;
  final bool showSignatures;
  final DateTime generated;

  bool get hasConflicts => rows.any((r) => r.hasConflict);

  /// Second line of a timetable cell: whatever the report is *not* about.
  String slotDetail(ScheduleEntry r) => switch (type) {
        ReportType.teacher => '${r.sectionLabel} · Room ${r.roomNumber}',
        ReportType.room => '${r.sectionLabel} · ${r.teacherName}',
        _ => '${r.teacherName} · Room ${r.roomNumber}',
      };

  String? get conflictNote {
    final n = rows.where((r) => r.hasConflict).length;
    if (n == 0) return null;
    final what = '$n class${n == 1 ? ' has' : 'es have'}';
    return type == ReportType.student
        ? 'Note: $what overlapping times (highlighted). The student should drop one of them on the Pick Schedule page.'
        : 'Note: $what scheduling conflicts (highlighted). See the Conflicts page for details.';
  }

  /// [entity] is the Teacher / Room / Section / Student the report is about (null for master).
  factory ReportData.forEntity({
    required ReportType type,
    required Object? entity,
    required List<ScheduleEntry> rows,
    String school = '',
    String schoolYear = '',
  }) {
    final minutes = rows.fold(0, (n, r) => n + r.minutes);
    final totals = [
      ('Classes / week', '${rows.length}'),
      ('Hours / week', hoursLabel(minutes)),
      ('Subjects', '${rows.map((r) => r.subjectId).toSet().length}'),
    ];
    final (subjectLine, meta) = switch (entity) {
      Teacher t => (t.name, [('Department', _dash(t.department)), ('Specialization', _dash(t.specialization))]),
      Room r => ('Room ${r.roomNumber}', [('Building', _dash(r.building)), ('Type', r.roomType), ('Capacity', '${r.capacity}')]),
      Section s => (s.label, [('Program', s.program), ('Year Level', s.yearLevel), ('Section', s.name)]),
      Student s => (s.name, [('Student No.', s.studentNo), ('Program', s.program), ('Year Level', s.yearLevel)]),
      _ => (
          'All classes',
          [
            ('Sections', '${rows.map((r) => r.sectionId).toSet().length}'),
            ('Instructors', '${rows.map((r) => r.teacherId).toSet().length}'),
          ]
        ),
    };
    return ReportData(
      type: type,
      title: type.title,
      subjectLine: subjectLine,
      meta: [...meta, ...totals],
      rows: rows,
      school: school,
      schoolYear: schoolYear,
      showTimetable: type != ReportType.master,
    );
  }

  /// The (filtered) list on the Schedules page.
  factory ReportData.scheduleList(List<ScheduleEntry> rows, {required String filterSummary}) => ReportData(
        type: ReportType.master,
        title: 'Class Schedule List',
        subjectLine: filterSummary,
        meta: [('Classes', '${rows.length}')],
        rows: rows,
        showTimetable: false,
        showSignatures: false,
      );

  static String _dash(String s) => s.isEmpty ? '—' : s;
}

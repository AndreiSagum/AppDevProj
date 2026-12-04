import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../reports/report_data.dart';
import '../reports/report_preview.dart';
import 'common.dart';

/// Teacher / Room / Section / Student schedule reports and the master schedule, as printable PDFs.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, this.args = const {}});
  final Map<String, Object?> args;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> with RepoListener<ReportsPage> {
  late ReportType type = (widget.args['type'] as ReportType?) ?? ReportType.teacher;
  late int? entityId = widget.args['id'] as int?;
  final school = TextEditingController();
  final schoolYear = TextEditingController();
  final debounce = Debouncer(const Duration(milliseconds: 500));
  bool settingsLoaded = false;

  List<Teacher> teachers = [];
  List<Room> rooms = [];
  List<Section> sections = [];
  List<Student> students = [];
  ReportData? data;
  int version = 0;

  @override
  void dispose() {
    school.dispose();
    schoolYear.dispose();
    debounce.dispose();
    super.dispose();
  }

  List<(int, String)> get choices => switch (type) {
        ReportType.teacher => [for (final t in teachers) (t.id, t.name)],
        ReportType.room => [for (final r in rooms) (r.id, r.label)],
        ReportType.section => [for (final s in sections) (s.id, s.label)],
        ReportType.student => [for (final s in students) (s.id, s.label)],
        ReportType.master => const [],
      };

  @override
  Future<void> reload() async {
    if (!settingsLoaded) {
      school.text = await repo.setting('school_name');
      schoolYear.text = await repo.setting('school_year');
      settingsLoaded = true;
    }
    final t = await repo.teachers();
    final r = await repo.rooms();
    final sec = await repo.sections();
    final st = await repo.students();

    ReportData? d;
    Object? entity;
    List<ScheduleEntry>? rows;
    switch (type) {
      case ReportType.teacher:
        entity = t.where((x) => x.id == entityId).firstOrNull;
        if (entity != null) rows = await repo.searchSchedules(ScheduleFilter(teacherId: entityId));
      case ReportType.room:
        entity = r.where((x) => x.id == entityId).firstOrNull;
        if (entity != null) rows = await repo.searchSchedules(ScheduleFilter(roomId: entityId));
      case ReportType.section:
        entity = sec.where((x) => x.id == entityId).firstOrNull;
        if (entity != null) rows = await repo.searchSchedules(ScheduleFilter(sectionId: entityId));
      case ReportType.student:
        entity = st.where((x) => x.id == entityId).firstOrNull;
        if (entity != null) rows = (await repo.studentSchedule(entityId!)).meetings;
      case ReportType.master:
        rows = await repo.searchSchedules(const ScheduleFilter());
    }
    if (rows != null) {
      d = ReportData.forEntity(
        type: type,
        entity: entity,
        rows: rows,
        school: school.text.trim(),
        schoolYear: schoolYear.text.trim(),
      );
    }
    if (!mounted) return;
    setState(() {
      teachers = t;
      rooms = r;
      sections = sec;
      students = st;
      data = d;
      version++;
    });
  }

  void _headerChanged() => debounce(() async {
        try {
          await repo.setSetting('school_name', school.text.trim());
          await repo.setSetting('school_year', schoolYear.text.trim());
        } on RepoException catch (e) {
          if (mounted) showMessage(context, e.message);
        }
        reload();
      });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Reports', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('Printable schedules per instructor, room, section or student, and the full master schedule. '
            'Use the print button under the preview, or save it as a PDF.',
            style: TextStyle(color: kMuted)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(spacing: 10, runSpacing: 10, children: [
              Picker<ReportType>(
                label: 'Report',
                width: 240,
                value: type,
                items: [for (final t in ReportType.values) (t, t.title)],
                onChanged: (v) {
                  setState(() => (type = v ?? type, entityId = null));
                  reload();
                },
              ),
              if (type != ReportType.master)
                Picker<int>(
                  label: type.pickLabel,
                  width: 280,
                  value: entityId,
                  nullLabel: 'Select ${type.pickLabel.toLowerCase()}…',
                  items: choices,
                  onChanged: (v) {
                    setState(() => entityId = v);
                    reload();
                  },
                ),
              SizedBox(
                width: 280,
                child: TextField(
                  controller: school,
                  decoration: const InputDecoration(labelText: 'School / college name (report header)'),
                  onChanged: (_) => _headerChanged(),
                ),
              ),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: schoolYear,
                  decoration: const InputDecoration(labelText: 'Semester and school year', hintText: '1st Semester, S.Y. 2026–2027'),
                  onChanged: (_) => _headerChanged(),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: data == null
                ? Center(child: EmptyState('Select a ${type.pickLabel.toLowerCase()} to generate the ${type.title.toLowerCase()}.'))
                : ReportPdfView(key: ValueKey(version), data: data!),
          ),
        ),
      ]),
    );
  }
}

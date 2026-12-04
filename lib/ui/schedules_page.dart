import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../reports/report_data.dart';
import '../reports/report_preview.dart';
import '../utils/time.dart';
import 'common.dart';
import 'schedule_form.dart';

/// Schedules: list, search, filter (teacher, room, subject, section, day), add/edit/delete, print.
class SchedulesPage extends StatefulWidget {
  const SchedulesPage({super.key, this.args = const {}});
  final Map<String, Object?> args;

  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> with RepoListener<SchedulesPage> {
  final search = TextEditingController();
  final debounce = Debouncer();
  int? teacherId, roomId, subjectId, sectionId;
  String? day;

  List<Subject> subjects = [];
  List<Teacher> teachers = [];
  List<Room> rooms = [];
  List<Section> sections = [];
  List<ScheduleEntry>? rows;

  @override
  void initState() {
    super.initState();
    final a = widget.args;
    teacherId = a['teacher_id'] as int?;
    roomId = a['room_id'] as int?;
    subjectId = a['subject_id'] as int?;
    sectionId = a['section_id'] as int?;
    day = a['day'] as String?;
  }

  @override
  void dispose() {
    search.dispose();
    debounce.dispose();
    super.dispose();
  }

  ScheduleFilter get filter => ScheduleFilter(
        query: search.text,
        teacherId: teacherId,
        roomId: roomId,
        subjectId: subjectId,
        sectionId: sectionId,
        day: day,
      );

  @override
  Future<void> reload() async {
    final results = await Future.wait([repo.subjects(), repo.teachers(), repo.rooms(), repo.sections()]);
    final r = await repo.searchSchedules(filter);
    if (!mounted) return;
    setState(() {
      subjects = results[0] as List<Subject>;
      teachers = results[1] as List<Teacher>;
      rooms = results[2] as List<Room>;
      sections = results[3] as List<Section>;
      rows = r;
    });
  }

  void _set(VoidCallback update) {
    setState(update);
    reload();
  }

  Future<void> _delete(ScheduleEntry r) async {
    final ok = await confirmDialog(context,
        title: 'Delete schedule',
        message: 'Delete ${r.subjectCode} for ${r.sectionLabel} on ${r.day}, '
            '${fmtRange(r.startTime, r.endTime)}? This cannot be undone.');
    if (!ok) return;
    try {
      await repo.deleteSchedule(r.id);
      if (mounted) showMessage(context, 'Schedule deleted.', success: true);
    } on RepoException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  String _filterSummary() {
    String? name<T>(List<T> list, int? id, int Function(T) idOf, String Function(T) label) {
      if (id == null) return null;
      final match = list.where((x) => idOf(x) == id);
      return match.isEmpty ? null : label(match.first);
    }

    final parts = [
      if (search.text.trim().isNotEmpty) 'Search: "${search.text.trim()}"',
      if (name(teachers, teacherId, (t) => t.id, (t) => t.name) case final n?) 'Instructor: $n',
      if (name(rooms, roomId, (r) => r.id, (r) => r.roomNumber) case final n?) 'Room: $n',
      if (name(subjects, subjectId, (s) => s.id, (s) => s.code) case final n?) 'Subject: $n',
      if (name(sections, sectionId, (s) => s.id, (s) => s.label) case final n?) 'Section: $n',
      if (day != null) 'Day: $day',
    ];
    return parts.isEmpty ? 'All schedules' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    final conflicted = list?.where((r) => r.hasConflict).length ?? 0;

    return PageBody(
      title: 'Class Schedules',
      subtitle: 'Assign subjects, instructors, rooms, days and times. Conflicting rows are highlighted.',
      actions: [
        OutlinedButton.icon(
          onPressed: list == null || list.isEmpty
              ? null
              : () => showReportPreview(context, ReportData.scheduleList(list, filterSummary: _filterSummary())),
          icon: const Icon(Icons.print_outlined),
          label: const Text('Print list'),
        ),
        FilledButton.icon(
          onPressed: () => showScheduleForm(context, defaults: filter),
          icon: const Icon(Icons.add),
          label: const Text('Add Schedule'),
        ),
      ],
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(
                width: 300,
                child: TextField(
                  controller: search,
                  decoration: const InputDecoration(
                    labelText: 'Search',
                    hintText: 'Subject, instructor, room, section or day…',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) => debounce(reload),
                ),
              ),
              Picker<int>(
                label: 'Instructor',
                value: teacherId,
                nullLabel: 'All instructors',
                items: [for (final t in teachers) (t.id, t.name)],
                onChanged: (v) => _set(() => teacherId = v),
              ),
              Picker<int>(
                label: 'Room',
                value: roomId,
                nullLabel: 'All rooms',
                width: 150,
                items: [for (final r in rooms) (r.id, r.roomNumber)],
                onChanged: (v) => _set(() => roomId = v),
              ),
              Picker<int>(
                label: 'Subject',
                value: subjectId,
                nullLabel: 'All subjects',
                items: [for (final s in subjects) (s.id, s.label)],
                onChanged: (v) => _set(() => subjectId = v),
              ),
              Picker<int>(
                label: 'Section',
                value: sectionId,
                nullLabel: 'All sections',
                items: [for (final s in sections) (s.id, s.label)],
                onChanged: (v) => _set(() => sectionId = v),
              ),
              Picker<String>(
                label: 'Day',
                value: day,
                nullLabel: 'All days',
                width: 150,
                items: [for (final d in kDays) (d, d)],
                onChanged: (v) => _set(() => day = v),
              ),
              TextButton(
                onPressed: () => _set(() {
                  search.clear();
                  teacherId = roomId = subjectId = sectionId = null;
                  day = null;
                }),
                child: const Text('Clear'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: list == null
              ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              : list.isEmpty
                  ? EmptyState(subjects.isEmpty
                      ? 'No schedules yet. Start by adding subjects, instructors, rooms and sections.'
                      : 'No schedules match your search.')
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      WideTable(
                        columns: const [
                          DataColumn(label: Text('Day')),
                          DataColumn(label: Text('Start Time')),
                          DataColumn(label: Text('End Time')),
                          DataColumn(label: Text('Subject Code')),
                          DataColumn(label: Text('Subject Name')),
                          DataColumn(label: Text('Instructor Name')),
                          DataColumn(label: Text('Room No.')),
                          DataColumn(label: Text('Section')),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('')),
                        ],
                        rows: [
                          for (final r in list)
                            DataRow(
                              color: r.hasConflict ? const WidgetStatePropertyAll(kConflictRow) : null,
                              cells: [
                                DataCell(Text(r.day)),
                                DataCell(Text(fmtTime(r.startTime))),
                                DataCell(Text(fmtTime(r.endTime))),
                                DataCell(Text(r.subjectCode, style: const TextStyle(fontWeight: FontWeight.w600))),
                                DataCell(Text(r.subjectName)),
                                DataCell(Text(r.teacherName)),
                                DataCell(Text(r.roomNumber)),
                                DataCell(Text(r.sectionLabel)),
                                DataCell(conflictPills(r.conflicts)),
                                DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                                  IconButton(
                                    tooltip: 'Edit',
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    onPressed: () => showScheduleForm(context, existing: r),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    icon: const Icon(Icons.delete_outline, size: 20, color: kDanger),
                                    onPressed: () => _delete(r),
                                  ),
                                ])),
                              ],
                            ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
                          Text('Showing ${list.length} schedule${list.length == 1 ? '' : 's'}',
                              style: const TextStyle(color: kMuted)),
                          if (conflicted > 0)
                            Text('$conflicted with conflicts — see the Conflicts page',
                                style: const TextStyle(color: kDanger)),
                        ]),
                      ),
                    ]),
        ),
      ],
    );
  }
}

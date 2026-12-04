import 'package:flutter/material.dart';

import '../app.dart';
import '../data/entities.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../utils/time.dart';
import 'common.dart';
import 'records_page.dart';
import 'schedule_form.dart';

/// Each instructor's fixed room and fixed weekly time slots. Sections take the available slots
/// (Schedules page); students then pick from the classes the sections took (Pick Schedule).
class TeacherSchedulePage extends StatefulWidget {
  const TeacherSchedulePage({super.key, this.args = const {}});
  final Map<String, Object?> args;

  @override
  State<TeacherSchedulePage> createState() => _TeacherSchedulePageState();
}

class _TeacherSchedulePageState extends State<TeacherSchedulePage> with RepoListener<TeacherSchedulePage> {
  List<Teacher> teachers = [];
  List<Room> rooms = [];
  List<TeacherSlot>? slots;
  int? teacherId;

  @override
  void initState() {
    super.initState();
    teacherId = widget.args['teacher'] as int?;
  }

  Teacher? get teacher => teachers.where((t) => t.id == teacherId).firstOrNull;

  @override
  Future<void> reload() async {
    final t = await repo.teachers();
    final r = await repo.rooms();
    final id = teacherId ?? t.firstOrNull?.id;
    final s = id == null ? <TeacherSlot>[] : await repo.teacherSlots(teacherId: id);
    if (mounted) setState(() => (teachers = t, rooms = r, teacherId = id, slots = s));
  }

  void _select(int? id) {
    setState(() => (teacherId = id, slots = null));
    reload();
  }

  Future<void> _editTeacher() async {
    final rows = await repo.listRecords(EntityKind.teachers);
    final row = rows.where((r) => r['id'] == teacherId).firstOrNull;
    if (row != null && mounted) await showRecordForm(context, EntityKind.teachers, row: row);
  }

  Future<void> _delete(TeacherSlot s) async {
    final ok = await confirmDialog(context,
        title: 'Remove time slot', message: 'Remove ${s.label} from ${s.teacherName}\'s schedule?');
    if (!ok) return;
    try {
      await repo.deleteSlot(s.id);
      if (mounted) showMessage(context, 'Time slot removed.', success: true);
    } on RepoException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = teacher;
    final list = slots;
    final room = rooms.where((r) => r.id == t?.roomId).firstOrNull;
    final taken = list?.where((s) => s.isTaken).length ?? 0;

    return PageBody(
      title: 'Instructor Schedules',
      subtitle: 'Each instructor has a fixed room, fixed working hours and fixed weekly time slots inside those '
          'hours. Sections take the available slots on the Schedules page; time and room can\'t be changed there.',
      actions: [
        FilledButton.icon(
          onPressed: t == null ? null : () => showSlotForm(context, t),
          icon: const Icon(Icons.add),
          label: const Text('Add Time Slots'),
        ),
      ],
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(spacing: 18, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Picker<int>(
                label: 'Instructor',
                width: 260,
                value: teacherId,
                items: [for (final x in teachers) (x.id, x.name)],
                onChanged: _select,
              ),
              if (t != null) ...[
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.meeting_room_outlined, size: 20, color: kMuted),
                  const SizedBox(width: 6),
                  Text(room == null ? 'No fixed room yet' : 'Fixed room: ${room.label}',
                      style: TextStyle(fontWeight: FontWeight.w600, color: room == null ? kDanger : null)),
                ]),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.schedule, size: 20, color: kMuted),
                  const SizedBox(width: 6),
                  Text('Hours: ${t.hoursLabel}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
                TextButton(onPressed: _editTeacher, child: Text(room == null ? 'Set room' : 'Change room / hours')),
                if (list != null)
                  Text('${list.length} slot${list.length == 1 ? '' : 's'} · $taken taken · '
                      '${list.length - taken} available', style: const TextStyle(color: kMuted)),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: t == null
              ? const EmptyState('Add an instructor on the Instructors page first.')
              : list == null
                  ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                  : list.isEmpty
                      ? EmptyState('${t.name} has no time slots yet. Click “Add Time Slots” to set their schedule.')
                      : WideTable(
                          columns: const [
                            DataColumn(label: Text('Day')),
                            DataColumn(label: Text('Time')),
                            DataColumn(label: Text('Subject')),
                            DataColumn(label: Text('Room')),
                            DataColumn(label: Text('Status')),
                            DataColumn(label: Text('')),
                          ],
                          rows: [
                            for (final s in list)
                              DataRow(cells: [
                                DataCell(Text(s.day, style: const TextStyle(fontWeight: FontWeight.w600))),
                                DataCell(Text(fmtRange(s.startTime, s.endTime))),
                                DataCell(Text('${s.subjectCode} – ${s.subjectName}')),
                                DataCell(Text(s.roomNumber)),
                                DataCell(s.isTaken
                                    ? Pill('TAKEN · ${s.sectionLabel}',
                                        color: const Color(0xFF475467), background: const Color(0xFFEEF1F6))
                                    : Pill.ok('AVAILABLE')),
                                DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                                  if (!s.isTaken)
                                    TextButton(
                                      onPressed: () => showScheduleForm(context,
                                          defaults: ScheduleFilter(teacherId: s.teacherId), slotId: s.id),
                                      child: const Text('Assign to section'),
                                    ),
                                  IconButton(
                                    tooltip: 'Edit',
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    onPressed: () => showSlotForm(context, t, existing: s),
                                  ),
                                  IconButton(
                                    tooltip: 'Remove',
                                    icon: const Icon(Icons.delete_outline, size: 20, color: kDanger),
                                    onPressed: () => _delete(s),
                                  ),
                                ])),
                              ]),
                          ],
                        ),
        ),
      ],
    );
  }
}

/// Add time slots to [teacher]'s fixed schedule (one per chosen day), or edit one slot.
Future<void> showSlotForm(BuildContext context, Teacher teacher, {TeacherSlot? existing}) async {
  final repo = AppScope.of(context).repo;
  final subjects = await repo.subjects();
  final rooms = await repo.rooms();
  if (!context.mounted) return;
  if (subjects.isEmpty) {
    showMessage(context, 'Add at least one subject first.', error: true);
    return;
  }
  if (teacher.roomId == null) {
    showMessage(context, '${teacher.name} has no fixed room yet. Set one on the Instructors page first.', error: true);
    return;
  }
  final room = rooms.where((r) => r.id == teacher.roomId).firstOrNull;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SlotFormDialog(repo: repo, teacher: teacher, room: room, subjects: subjects, existing: existing),
  );
}

class _SlotFormDialog extends StatefulWidget {
  const _SlotFormDialog({
    required this.repo,
    required this.teacher,
    required this.room,
    required this.subjects,
    this.existing,
  });
  final Repository repo;
  final Teacher teacher;
  final Room? room;
  final List<Subject> subjects;
  final TeacherSlot? existing;

  @override
  State<_SlotFormDialog> createState() => _SlotFormDialogState();
}

class _SlotFormDialogState extends State<_SlotFormDialog> {
  int? subjectId;
  final Set<String> days = {};
  String? start, end;
  List<String>? problems; // null = incomplete
  String? error;
  bool saving = false;
  int _seq = 0;

  bool get editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      subjectId = e.subjectId;
      days.add(e.day);
      start = e.startTime;
      end = e.endTime;
    }
    _check();
  }

  SlotInput? get _input => subjectId == null || days.isEmpty || start == null || end == null
      ? null
      : SlotInput(
          teacherId: widget.teacher.id,
          subjectId: subjectId!,
          days: kDays.where(days.contains).toList(),
          startTime: start!,
          endTime: end!,
        );

  Future<void> _check() async {
    final input = _input;
    final seq = ++_seq;
    if (input == null) {
      setState(() => problems = null);
      return;
    }
    try {
      final p = await widget.repo.checkSlot(input, id: widget.existing?.id);
      if (mounted && seq == _seq) setState(() => problems = p);
    } on RepoException catch (e) {
      if (mounted && seq == _seq) setState(() => problems = [e.message]);
    }
  }

  void _changed(VoidCallback update) {
    setState(() {
      update();
      error = null;
    });
    _check();
  }

  /// The periods inside the instructor's working hours (plus the slot's own time when editing an
  /// older slot that doesn't match a period).
  late final List<(String, String)> periods = [
    ...periodsWithin(widget.teacher.hoursFrom, widget.teacher.hoursTo),
    if (widget.existing case final e?
        when !periodsWithin(widget.teacher.hoursFrom, widget.teacher.hoursTo).contains((e.startTime, e.endTime)))
      (e.startTime, e.endTime),
  ];

  Future<void> _save() async {
    final input = _input;
    if (input == null) {
      setState(() => error = 'Choose a subject, at least one day, and a period.');
      return;
    }
    setState(() => saving = true);
    try {
      await widget.repo.saveSlots(input, id: widget.existing?.id);
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(
          context,
          editing
              ? 'Time slot updated.'
              : 'Added ${input.days.length} time slot${input.days.length == 1 ? '' : 's'} to ${widget.teacher.name}\'s schedule.',
          success: true);
    } on RepoException catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = problems;

    return AlertDialog(
      title: Text('${editing ? 'Edit time slot' : 'Add time slots'} · ${widget.teacher.name}'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (error != null) ...[ErrorBox(error!), const SizedBox(height: 14)],
            if (widget.existing?.isTaken ?? false) ...[
              Text('This slot is taken by ${widget.existing!.sectionLabel}; changing it moves their class too.',
                  style: const TextStyle(color: Color(0xFFB54708))),
              const SizedBox(height: 14),
            ],
            Picker<int>(
              label: 'Subject *',
              width: null,
              value: subjectId,
              nullLabel: 'Select subject…',
              items: [for (final s in widget.subjects) (s.id, s.label)],
              onChanged: (v) => _changed(() => subjectId = v),
            ),
            const SizedBox(height: 14),
            Text(editing ? 'Day *' : 'Days * (one slot is added for each day)',
                style: const TextStyle(fontSize: 12.5, color: kMuted)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in kDays)
                FilterChip(
                  label: Text(kDayCodes[d]!),
                  tooltip: d,
                  selected: days.contains(d),
                  onSelected: (on) => _changed(() {
                    if (editing) days.clear();
                    on ? days.add(d) : days.remove(d);
                  }),
                ),
              if (!editing) ...[
                const SizedBox(width: 8),
                for (final MapEntry(key: name, value: pattern) in kDayPatterns.entries)
                  ActionChip(
                    label: Text(name),
                    tooltip: pattern.join(' / '),
                    onPressed: () => _changed(() => days
                      ..clear()
                      ..addAll(pattern)),
                  ),
              ],
            ]),
            const SizedBox(height: 14),
            Text('Time * (periods within ${widget.teacher.name}\'s hours, ${widget.teacher.hoursLabel})',
                style: const TextStyle(fontSize: 12.5, color: kMuted)),
            const SizedBox(height: 6),
            if (periods.isEmpty)
              const Text('No class periods fit inside this instructor\'s working hours. Change the hours on the '
                  'Instructors page.', style: TextStyle(color: kDanger))
            else
              for (final (title, group) in [
                ('Lecture (1.5 hrs)', periods.where((p) => !kLabBlocks.contains(p)).toList()),
                ('Laboratory (3 hrs)', periods.where(kLabBlocks.contains).toList()),
              ])
                if (group.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final (from, to) in group)
                          ChoiceChip(
                            label: Text(fmtRange(from, to)),
                            selected: start == from && end == to,
                            onSelected: (_) => _changed(() => (start = from, end = to)),
                          ),
                      ]),
                    ]),
                  ),
            const SizedBox(height: 14),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Room (instructor\'s fixed room)', enabled: false),
              child: Text(widget.room?.label ?? '—'),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p == null ? const Color(0xFFF8F9FC) : (p.isEmpty ? kSuccessSoft : kDangerSoft),
                borderRadius: BorderRadius.circular(8),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(
                    fontSize: 13, color: p == null ? kMuted : (p.isEmpty ? kSuccess : const Color(0xFF912018))),
                child: p == null
                    ? const Text('Choose the subject, days and period to check for conflicts.')
                    : p.isEmpty
                        ? Text('No conflicts. ${widget.teacher.name} and ${widget.room?.label ?? 'the room'} '
                            'are free at this time.')
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            for (final m in p)
                              Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $m')),
                          ]),
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: saving || (p?.isNotEmpty ?? false) ? null : _save,
          child: Text(editing ? 'Save changes' : 'Add slots'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../utils/time.dart';
import 'common.dart';

/// Add ([existing] == null) or edit a class. A block section takes one or more of a
/// instructor's available fixed time slots; the subject, day, time and room all come from the slot
/// and can't be changed here. Conflicts are checked live, and saving a conflicting class needs
/// an explicit "Save anyway". [slotId] pre-selects a slot (from Instructor Schedules).
Future<void> showScheduleForm(
  BuildContext context, {
  ScheduleEntry? existing,
  ScheduleFilter? defaults,
  int? slotId,
}) async {
  final repo = AppScope.of(context).repo;
  final teachers = await repo.teachers();
  final sections = await repo.sections();
  final slots = await repo.teacherSlots();
  if (!context.mounted) return;
  final missing = [
    if (teachers.isEmpty) 'teachers',
    if (sections.isEmpty) 'sections',
    if (slots.isEmpty) 'instructor time slots (Instructor Schedules)',
  ];
  if (missing.isNotEmpty) {
    showMessage(context, 'Add at least one record in: ${missing.join(', ')} before creating classes.', error: true);
    return;
  }
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ScheduleFormDialog(
      repo: repo,
      teachers: teachers,
      sections: sections,
      slots: slots,
      existing: existing,
      defaults: defaults,
      slotId: slotId,
    ),
  );
}

class _ScheduleFormDialog extends StatefulWidget {
  const _ScheduleFormDialog({
    required this.repo,
    required this.teachers,
    required this.sections,
    required this.slots,
    this.existing,
    this.defaults,
    this.slotId,
  });
  final Repository repo;
  final List<Teacher> teachers;
  final List<Section> sections;
  final List<TeacherSlot> slots;
  final ScheduleEntry? existing;
  final ScheduleFilter? defaults;
  final int? slotId;

  @override
  State<_ScheduleFormDialog> createState() => _ScheduleFormDialogState();
}

class _ScheduleFormDialogState extends State<_ScheduleFormDialog> {
  int? sectionId, teacherId;
  final Set<int> chosen = {};
  bool showTaken = false;

  // Live conflict panel state
  bool checking = false;
  List<ConflictHit>? conflicts; // null = not checked yet
  String? panelError;
  String? formError;
  bool force = false;
  bool saving = false;
  int _seq = 0;

  bool get editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final d = widget.defaults;
    final preset = widget.slots.where((s) => s.id == (e?.slotId ?? widget.slotId)).firstOrNull;
    sectionId = e?.sectionId ?? d?.sectionId;
    teacherId = preset?.teacherId ?? e?.teacherId ?? d?.teacherId;
    if (preset != null) chosen.add(preset.id);
    _check();
  }

  /// The chosen instructor's slots: available ones (plus this class's own slot when editing).
  List<TeacherSlot> get teacherSlots => [
        for (final s in widget.slots)
          if (s.teacherId == teacherId && (showTaken || !s.isTaken || s.scheduleId == widget.existing?.id)) s,
      ];

  bool _selectable(TeacherSlot s) => !s.isTaken || s.scheduleId == widget.existing?.id;

  void _changed(VoidCallback update) {
    setState(() {
      update();
      force = false;
      formError = null;
    });
    _check();
  }

  Future<void> _check() async {
    final seq = ++_seq;
    if (sectionId == null || chosen.isEmpty) {
      setState(() => (conflicts = null, panelError = null));
      return;
    }
    setState(() => checking = true);
    try {
      final hits = await widget.repo
          .checkConflicts(slotIds: chosen.toList(), sectionId: sectionId!, excludeId: widget.existing?.id);
      if (mounted && seq == _seq) setState(() => (conflicts = hits, panelError = null, checking = false));
    } on RepoException catch (e) {
      if (mounted && seq == _seq) setState(() => (panelError = e.message, checking = false));
    }
  }

  Future<void> _save() async {
    if (sectionId == null || chosen.isEmpty) {
      setState(() => formError = 'Choose a section, an instructor and at least one of the instructor\'s time slots.');
      return;
    }
    setState(() => saving = true);
    try {
      final saved = await widget.repo.saveSchedule(
        slotIds: chosen.toList(),
        sectionId: sectionId!,
        id: widget.existing?.id,
        force: force,
      );
      if (!mounted) return;
      Navigator.pop(context);
      final n = chosen.length;
      showMessage(
        context,
        saved.isEmpty
            ? (editing ? 'Class updated.' : 'Added $n class${n == 1 ? '' : 'es'}.')
            : 'Saved with ${saved.length} conflict${saved.length == 1 ? '' : 's'}.',
        success: saved.isEmpty,
        error: saved.isNotEmpty,
      );
    } on ScheduleConflictException catch (e) {
      setState(() {
        conflicts = e.conflicts;
        force = true;
        formError = 'This conflicts with the section\'s other classes. Choose other slots, '
            'or choose "Save anyway" to keep it and resolve the conflict later.';
      });
    } on RepoException catch (e) {
      setState(() => formError = e.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teacher = widget.teachers.where((t) => t.id == teacherId).firstOrNull;
    final list = teacherSlots;
    final room = widget.slots.where((s) => s.teacherId == teacherId).firstOrNull?.roomNumber;

    return AlertDialog(
      title: Text(editing ? 'Edit Class' : 'Add Classes'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (formError != null) ...[ErrorBox(formError!), const SizedBox(height: 14)],
            Row(children: [
              Expanded(
                child: Picker<int>(
                  label: 'Section *',
                  width: null,
                  value: sectionId,
                  nullLabel: 'Select section…',
                  items: [for (final s in widget.sections) (s.id, s.label)],
                  onChanged: (v) => _changed(() => sectionId = v),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Picker<int>(
                  label: 'Instructor *',
                  width: null,
                  value: teacherId,
                  nullLabel: 'Select instructor…',
                  items: [for (final t in widget.teachers) (t.id, t.name)],
                  onChanged: (v) => _changed(() {
                    teacherId = v;
                    chosen.clear();
                  }),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: Text(
                  teacher == null
                      ? 'Choose an instructor to see their available time slots.'
                      : '${teacher.name}\'s ${editing ? 'time slots (choose one)' : 'available time slots'}'
                          '${room == null ? '' : ' · Room $room'}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (teacher != null)
                FilterChip(
                  label: const Text('Show taken'),
                  selected: showTaken,
                  onSelected: (v) => setState(() => showTaken = v),
                ),
            ]),
            const SizedBox(height: 4),
            const Text('Subject, day, time and room are fixed by the instructor\'s schedule.',
                style: TextStyle(color: kMuted, fontSize: 12.5)),
            const SizedBox(height: 8),
            if (teacher != null)
              Container(
                constraints: const BoxConstraints(maxHeight: 300),
                decoration: BoxDecoration(border: Border.all(color: kBorder), borderRadius: BorderRadius.circular(8)),
                child: list.isEmpty
                    ? EmptyState('${teacher.name} has no available time slots. Add some in Instructor Schedules.')
                    : ListView(shrinkWrap: true, children: [
                        for (final s in list)
                          CheckboxListTile(
                            dense: true,
                            controlAffinity: ListTileControlAffinity.leading,
                            value: chosen.contains(s.id),
                            onChanged: _selectable(s)
                                ? (on) => _changed(() {
                                      if (editing) chosen.clear();
                                      on == true ? chosen.add(s.id) : chosen.remove(s.id);
                                    })
                                : null,
                            title: Text('${s.day} · ${fmtRange(s.startTime, s.endTime)}'),
                            subtitle: Text('${s.subjectCode} – ${s.subjectName} · Room ${s.roomNumber}'
                                '${s.isTaken && s.scheduleId != widget.existing?.id ? ' · taken by ${s.sectionLabel}' : ''}'),
                          ),
                      ]),
              ),
            const SizedBox(height: 16),
            _ConflictPanel(conflicts: conflicts, error: panelError, checking: checking),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: force ? FilledButton.styleFrom(backgroundColor: const Color(0xFFB54708)) : null,
          onPressed: saving ? null : _save,
          child: Text(force
              ? 'Save anyway'
              : editing
                  ? 'Save changes'
                  : 'Add ${chosen.length <= 1 ? 'class' : '${chosen.length} classes'}'),
        ),
      ],
    );
  }
}

class _ConflictPanel extends StatelessWidget {
  const _ConflictPanel({required this.conflicts, required this.error, required this.checking});
  final List<ConflictHit>? conflicts;
  final String? error;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    Widget box(Color bg, Color fg, Widget child) => Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
          child: DefaultTextStyle.merge(style: TextStyle(color: fg, fontSize: 13), child: child),
        );

    if (error != null) return box(kDangerSoft, const Color(0xFF912018), Text(error!));
    final c = conflicts;
    if (c == null) {
      return box(const Color(0xFFF8F9FC), kMuted,
          Text(checking ? 'Checking for conflicts…' : 'Choose a section and the instructor\'s time slots to check for conflicts.'));
    }
    if (c.isEmpty) {
      return box(kSuccessSoft, kSuccess,
          const Text('No conflicts. The section is free at these times, and the instructor and room are reserved by the slots.'));
    }
    return box(
      kDangerSoft,
      const Color(0xFF912018),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${c.length} conflict${c.length == 1 ? '' : 's'} found:', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        for (final m in c.expand((h) => h.messages)) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $m')),
      ]),
    );
  }
}

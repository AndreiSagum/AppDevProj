import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../logic/enrollment.dart';
import '../reports/report_data.dart';
import '../utils/time.dart';
import 'common.dart';

/// Every instructor has their own class schedule; a student picks one class per subject from them.
class PickSchedulePage extends StatefulWidget {
  const PickSchedulePage({super.key, this.args = const {}});
  final Map<String, Object?> args;

  @override
  State<PickSchedulePage> createState() => _PickSchedulePageState();
}

class _PickSchedulePageState extends State<PickSchedulePage> with RepoListener<PickSchedulePage> {
  static const _allYears = '__all__';

  final search = TextEditingController();
  final debounce = Debouncer();

  List<Student> students = [];
  List<Teacher> teachers = [];
  List<Subject> subjects = [];
  List<String> years = [];

  int? studentId;
  int? teacherId;
  int? subjectId;
  String? year; // null = student's own year level

  List<ClassOffering>? offers;
  StudentSchedule? mine;
  final Set<String> busy = {};

  @override
  void initState() {
    super.initState();
    studentId = widget.args['student'] as int?;
  }

  @override
  void dispose() {
    search.dispose();
    debounce.dispose();
    super.dispose();
  }

  Student? get student => students.where((s) => s.id == studentId).firstOrNull;

  @override
  Future<void> reload() async {
    final s = await repo.students();
    final t = await repo.teachers();
    final sub = await repo.subjects();
    final sec = await repo.sections();
    final current = s.where((x) => x.id == studentId).firstOrNull;
    List<ClassOffering>? o;
    StudentSchedule? m;
    if (current != null) {
      final g = year ?? current.yearLevel;
      o = await repo.offerings(
        studentId: current.id,
        teacherId: teacherId,
        subjectId: subjectId,
        yearLevel: g == _allYears ? null : g,
        query: search.text,
      );
      m = await repo.studentSchedule(current.id);
    }
    if (!mounted) return;
    setState(() {
      students = s;
      teachers = t;
      subjects = sub;
      years = {...sec.map((x) => x.yearLevel), ?current?.yearLevel}.toList()
        ..sort((a, b) => a.compareTo(b));
      offers = o;
      mine = m;
    });
  }

  void _set(VoidCallback update) {
    setState(update);
    reload();
  }

  Future<void> _pick(ClassOffering o) async {
    setState(() => busy.add(o.key));
    try {
      await repo.pickClass(studentId!, o);
      if (mounted) showMessage(context, 'Picked ${o.subjectCode} with ${o.teacherName}.', success: true);
    } on RepoException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
      reload();
    } finally {
      if (mounted) setState(() => busy.remove(o.key));
    }
  }

  Future<void> _drop(PickedClass c) async {
    try {
      await repo.dropClass(studentId!, c.enrollmentId);
      if (mounted) showMessage(context, 'Dropped ${c.subjectCode}.');
    } on RepoException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = student;
    return PageBody(
      title: 'Pick Schedule',
      subtitle: 'Every instructor has their own class schedule. Choose a student, then pick one class per subject '
          'from the instructors’ schedules.',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(
                child: Picker<int>(
                  label: 'Student',
                  width: null,
                  value: studentId,
                  nullLabel: 'Select a student…',
                  items: [for (final s in students) (s.id, '${s.name} (${s.studentNo}) · ${s.programYear}')],
                  onChanged: (v) => _set(() {
                    studentId = v;
                    year = null; // back to the new student's year level
                  }),
                ),
              ),
              if (students.isEmpty) ...[
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () => AppScope.of(context).nav.go(AppPage.students),
                  child: const Text('Add students first'),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 16),
        if (st == null)
          const Card(child: EmptyState('Select a student to see the instructors’ schedules they can pick from.'))
        else
          LayoutBuilder(builder: (context, c) {
            final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _filters(st),
              const SizedBox(height: 16),
              ..._teacherCards(),
            ]);
            final right = _MySchedule(schedule: mine, onDrop: _drop);
            if (c.maxWidth < 1000) return Column(children: [right, const SizedBox(height: 16), left]);
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 3, child: left),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: right),
            ]);
          }),
      ],
    );
  }

  Widget _filters(Student st) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: search,
                decoration: const InputDecoration(
                  labelText: 'Search',
                  hintText: 'Subject, instructor, day or room…',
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
              label: 'Subject',
              value: subjectId,
              nullLabel: 'All subjects',
              items: [for (final s in subjects) (s.id, s.label)],
              onChanged: (v) => _set(() => subjectId = v),
            ),
            Picker<String>(
              label: 'Year level',
              value: year ?? st.yearLevel,
              width: 170,
              items: [(_allYears, 'All year levels'), for (final g in years) (g, g)],
              onChanged: (v) => _set(() => year = v),
            ),
          ]),
        ),
      );

  List<Widget> _teacherCards() {
    final list = offers;
    if (list == null) return const [Center(child: CircularProgressIndicator())];
    if (list.isEmpty) {
      return const [Card(child: EmptyState('No classes match. Try “All year levels” or clear the search.'))];
    }
    final byTeacher = <int, List<ClassOffering>>{};
    for (final o in list) {
      byTeacher.putIfAbsent(o.teacherId, () => []).add(o);
    }
    final nav = AppScope.of(context).nav;
    return [
      for (final classes in byTeacher.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: SectionCard(
            title: classes.first.teacherName,
            trailing: TextButton(
              onPressed: () => nav.go(AppPage.reports, {'type': ReportType.teacher, 'id': classes.first.teacherId}),
              child: const Text('Full schedule'),
            ),
            child: Column(children: [
              if (teachers.where((t) => t.id == classes.first.teacherId).firstOrNull case final t?)
                if (t.department.isNotEmpty || t.specialization.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text([t.department, t.specialization].where((x) => x.isNotEmpty).join(' · '),
                          style: const TextStyle(color: kMuted, fontSize: 13)),
                    ),
                  ),
              for (final (i, o) in classes.indexed) ...[
                if (i > 0) const Divider(height: 1),
                _OfferTile(offer: o, busy: busy.contains(o.key), onPick: () => _pick(o)),
              ],
            ]),
          ),
        ),
    ];
  }
}

class _OfferTile extends StatelessWidget {
  const _OfferTile({required this.offer, required this.busy, required this.onPick});
  final ClassOffering offer;
  final bool busy;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final o = offer;
    final dim = o.status == PickStatus.blocked || o.status == PickStatus.full;
    return Container(
      color: o.status == PickStatus.picked ? const Color(0xFFF3FBF7) : null,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Opacity(
            opacity: dim ? .75 : 1,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: '${o.subjectCode}  ', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: o.subjectName),
              ])),
              const SizedBox(height: 2),
              Text('${o.sectionLabel} · ${o.units} units · ${o.enrolled}/${o.capacity} students',
                  style: const TextStyle(color: kMuted, fontSize: 13)),
              const SizedBox(height: 3),
              for (final line in meetingSummary(o.meetings)) Text(line, style: const TextStyle(fontSize: 13)),
              if (o.reason.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(o.reason,
                      style: TextStyle(fontSize: 13, color: o.status == PickStatus.full ? kMuted : const Color(0xFF912018))),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        switch (o.status) {
          PickStatus.picked => Pill.ok('✓ PICKED'),
          PickStatus.available => FilledButton(onPressed: busy ? null : onPick, child: const Text('Pick')),
          PickStatus.full => const OutlinedButton(onPressed: null, child: Text('Full')),
          PickStatus.blocked => const OutlinedButton(onPressed: null, child: Text('Pick')),
        },
      ]),
    );
  }
}

class _MySchedule extends StatelessWidget {
  const _MySchedule({required this.schedule, required this.onDrop});
  final StudentSchedule? schedule;
  final ValueChanged<PickedClass> onDrop;

  @override
  Widget build(BuildContext context) {
    final s = schedule;
    if (s == null) return const Card(child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())));
    final nav = AppScope.of(context).nav;
    final clashIds = {for (final m in s.meetings) if (m.hasConflict) m.id};
    final byDay = [
      for (final d in kDays)
        if (s.meetings.any((m) => m.day == d)) (d, s.meetings.where((m) => m.day == d).toList()),
    ];

    return SectionCard(
      title: '${s.student.name}’s schedule',
      trailing: OutlinedButton.icon(
        onPressed: () => nav.go(AppPage.reports, {'type': ReportType.student, 'id': s.student.id}),
        icon: const Icon(Icons.print_outlined, size: 18),
        label: const Text('Print'),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${s.student.studentNo} · ${s.student.programYear}', style: const TextStyle(color: kMuted)),
        const SizedBox(height: 8),
        Text(
            '${s.classes.length} class${s.classes.length == 1 ? '' : 'es'} · ${s.units} of $kMaxUnitLoad units · '
            '${hoursLabel(s.minutes)} per week',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        if (s.overlaps > 0) ...[
          const SizedBox(height: 10),
          const ErrorBox('Some picked classes now overlap in time (an instructor’s schedule was changed). '
              'Drop one of the highlighted classes.'),
        ],
        const SizedBox(height: 8),
        if (s.classes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('No classes picked yet. Pick classes from the instructors’ schedules.', style: TextStyle(color: kMuted)),
          )
        else
          for (final c in s.classes)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.meetings.any((m) => clashIds.contains(m.id)) ? kDangerSoft : const Color(0xFFF8F9FC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: kBorder),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${c.subjectCode}  ${c.subjectName} (${c.units} units)', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${c.teacherName} · ${c.sectionLabel}', style: const TextStyle(color: kMuted, fontSize: 13)),
                    if (c.meetings.isEmpty)
                      const Text('No meeting times scheduled', style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic))
                    else
                      for (final line in meetingSummary(c.meetings)) Text(line, style: const TextStyle(fontSize: 13)),
                  ]),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: kDanger),
                  onPressed: () => onDrop(c),
                  child: const Text('Drop'),
                ),
              ]),
            ),
        if (byDay.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Text('WEEK AT A GLANCE', style: TextStyle(color: kMuted, fontSize: 12, letterSpacing: .8)),
          const SizedBox(height: 6),
          for (final (day, list) in byDay)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBorder))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 44, child: Text(shortDay(day), style: const TextStyle(fontWeight: FontWeight.bold))),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final m in list)
                      Text('${fmtRange(m.startTime, m.endTime)} · ${m.subjectCode} · Rm ${m.roomNumber}',
                          style: TextStyle(fontSize: 13, color: m.hasConflict ? kDanger : null)),
                  ]),
                ),
              ]),
            ),
        ],
      ]),
    );
  }
}

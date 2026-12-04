// Student schedule picking.
//
// A "class" is one subject taught by one teacher to one section block. Its meetings are all
// schedules with that subject/teacher/section (e.g. CC 102 with Ricardo Dela Cruz, BSIT 1-A,
// MW 7:30-9:00 lecture and F 7:30-10:30 laboratory). Each instructor's schedule is the list of
// their classes, and a student picks whole classes from those schedules, up to [kMaxUnitLoad] units.

import '../data/models.dart';
import '../utils/time.dart';
import 'conflicts.dart';

/// The most units a student may carry in one semester.
const int kMaxUnitLoad = 26;

/// Groups schedules into classes. [enrolledCounts] maps class key -> number of students.
/// [units] maps subject id -> units (lecture + laboratory).
List<ClassOffering> groupClasses(
  List<ScheduleEntry> schedules,
  Map<String, int> enrolledCounts, {
  Map<int, int> units = const {},
}) {
  final map = <String, ClassOffering>{};
  final sorted = [...schedules]..sort(ScheduleEntry.compare);
  for (final s in sorted) {
    final key = classKey(s.subjectId, s.teacherId, s.sectionId);
    final c = map.putIfAbsent(
      key,
      () => ClassOffering(
        subjectId: s.subjectId,
        subjectCode: s.subjectCode,
        subjectName: s.subjectName,
        teacherId: s.teacherId,
        teacherName: s.teacherName,
        sectionId: s.sectionId,
        sectionLabel: s.sectionLabel,
        yearLevel: s.yearLevel,
        units: units[s.subjectId] ?? 0,
      )..capacity = s.roomCapacity,
    );
    c.meetings.add(s);
    if (s.roomCapacity < c.capacity) c.capacity = s.roomCapacity; // the smallest room limits class size
  }
  for (final c in map.values) {
    c.enrolled = enrolledCounts[c.key] ?? 0;
  }
  return map.values.toList();
}

/// Sets [offering.status] / [offering.reason] for a student who already picked [picks].
void evaluateOffering(ClassOffering offering, List<PickedClass> picks) {
  void set(PickStatus s, [String reason = '']) {
    offering.status = s;
    offering.reason = reason;
  }

  if (picks.any((p) => p.key == offering.key)) return set(PickStatus.picked);

  for (final p in picks) {
    if (p.subjectId == offering.subjectId) {
      return set(PickStatus.blocked,
          'Already picked ${p.subjectCode} (${p.teacherName}, ${p.sectionLabel}). Drop it first to switch.');
    }
  }
  if (offering.meetings.isEmpty) return set(PickStatus.blocked, 'This class has no meeting times yet.');

  // Group clashes as "MATH7 (Mon/Wed/Fri 7:30 AM-8:30 AM)".
  final clashes = <String, ({String code, ScheduleEntry m, Set<String> days})>{};
  for (final m in offering.meetings) {
    for (final p in picks) {
      for (final pm in p.meetings) {
        if (!schedulesOverlap(m, pm)) continue;
        final k = '${p.subjectCode}|${pm.startTime}|${pm.endTime}';
        clashes.putIfAbsent(k, () => (code: p.subjectCode, m: pm, days: <String>{})).days.add(pm.day);
      }
    }
  }
  if (clashes.isNotEmpty) {
    final list = clashes.values
        .map((c) => '${c.code} (${dayPattern(c.days)} ${fmtTime(c.m.startTime)}-${fmtTime(c.m.endTime)})');
    return set(PickStatus.blocked, 'Time conflict with ${list.join(', ')}.');
  }
  final load = picks.fold(0, (n, p) => n + p.units);
  if (load + offering.units > kMaxUnitLoad) {
    return set(PickStatus.blocked,
        'Would exceed the $kMaxUnitLoad-unit load ($load units picked + ${offering.units}).');
  }
  if (offering.enrolled >= offering.capacity) return set(PickStatus.full, 'Class is full.');
  set(PickStatus.available);
}

/// Ids of meetings in a student's picked classes that overlap a different picked class.
Set<int> overlappingMeetingIds(List<PickedClass> picks) {
  final all = [
    for (final p in picks)
      for (final m in p.meetings) (key: p.key, m: m),
  ];
  final ids = <int>{};
  for (var i = 0; i < all.length; i++) {
    for (var j = i + 1; j < all.length; j++) {
      if (all[i].key != all[j].key && schedulesOverlap(all[i].m, all[j].m)) {
        ids
          ..add(all[i].m.id)
          ..add(all[j].m.id);
      }
    }
  }
  return ids;
}

/// "MW · 7:30 AM – 9:00 AM · Room CL1" lines for a class's meetings.
List<String> meetingSummary(List<ScheduleEntry> meetings) {
  final groups = <String, ({ScheduleEntry m, List<String> days})>{};
  for (final m in meetings) {
    groups
        .putIfAbsent('${m.startTime}|${m.endTime}|${m.roomNumber}', () => (m: m, days: <String>[]))
        .days
        .add(m.day);
  }
  return [
    for (final g in groups.values)
      '${dayPattern(g.days)} · ${fmtRange(g.m.startTime, g.m.endTime)} · Room ${g.m.roomNumber}',
  ];
}

// Conflict Detection Module.
//
// Two schedules overlap when they are on the same day and
//   a.start < b.end AND b.start < a.end
// (back-to-back classes such as 08:00-09:00 and 09:00-10:00 do NOT overlap).
// An overlap is a conflict when the pair shares a teacher, a room or a section.

import '../data/models.dart';
import '../utils/time.dart';

bool schedulesOverlap(ScheduleEntry a, ScheduleEntry b) =>
    a.day == b.day && timesOverlap(a.startTime, a.endTime, b.startTime, b.endTime);

List<ConflictType> conflictTypesBetween({
  required int teacherA,
  required int roomA,
  required int sectionA,
  required ScheduleEntry b,
}) =>
    [
      if (teacherA == b.teacherId) ConflictType.teacher,
      if (roomA == b.roomId) ConflictType.room,
      if (sectionA == b.sectionId) ConflictType.section,
    ];

String _when(ScheduleEntry s) => '${s.day} ${fmtTime(s.startTime)}-${fmtTime(s.endTime)}';

/// Human-readable explanation of why [other] clashes with the record being checked.
String describeConflict(ConflictType type, ScheduleEntry other) {
  switch (type) {
    case ConflictType.teacher:
      return 'Instructor conflict: ${other.teacherName} is already teaching ${other.subjectCode} '
          '(${other.sectionLabel}, Room ${other.roomNumber}, ${_when(other)}).';
    case ConflictType.room:
      return 'Room conflict: Room ${other.roomNumber} is already used by ${other.subjectCode} '
          '(${other.sectionLabel}, ${other.teacherName}, ${_when(other)}).';
    case ConflictType.section:
      return 'Section conflict: ${other.sectionLabel} already has ${other.subjectCode} '
          'with ${other.teacherName} in Room ${other.roomNumber} (${_when(other)}).';
    case ConflictType.student:
      return 'Time overlap with ${other.subjectCode} (${_when(other)}).';
  }
}

/// Conflicts a proposed (new or edited) schedule would have with [existing] schedules.
/// [excludeId] is the id of the record being edited, so it is not compared with itself.
List<ConflictHit> findConflictsFor(ScheduleInput c, Iterable<ScheduleEntry> existing, {int? excludeId}) {
  final hits = <ConflictHit>[];
  for (final other in existing) {
    if (other.id == excludeId || other.day != c.day) continue;
    if (!timesOverlap(c.startTime, c.endTime, other.startTime, other.endTime)) continue;
    final types = conflictTypesBetween(teacherA: c.teacherId, roomA: c.roomId, sectionA: c.sectionId, b: other);
    if (types.isEmpty) continue;
    hits.add(ConflictHit(
      other: other,
      types: types,
      messages: [for (final t in types) describeConflict(t, other)],
    ));
  }
  hits.sort((x, y) => x.other.startTime.compareTo(y.other.startTime));
  return hits;
}

/// Teacher and room conflicts a new or edited teacher slot would have with the teachers'
/// existing fixed slots. A teacher can't be in two places at once, and a room can't hold two
/// instructors' classes at once, so these are refused when the slot is saved.
/// [roomOf] gives each instructor's fixed room; [excludeId] is the slot being edited.
List<String> findSlotConflicts({
  required int teacherId,
  required String teacherName,
  required int? roomId,
  required String day,
  required String startTime,
  required String endTime,
  required Iterable<TeacherSlot> existing,
  int? excludeId,
}) {
  final messages = <String>[];
  for (final s in existing.toList()..sort(TeacherSlot.compare)) {
    if (s.id == excludeId || s.day != day || !timesOverlap(startTime, endTime, s.startTime, s.endTime)) continue;
    final when = '${s.day} ${fmtTime(s.startTime)}-${fmtTime(s.endTime)}';
    if (s.teacherId == teacherId) {
      messages.add('Instructor conflict: $teacherName already has ${s.subjectCode} on $when.');
    } else if (roomId != null && s.roomId == roomId) {
      messages.add('Room conflict: Room ${s.roomNumber} is already used by ${s.teacherName} '
          '(${s.subjectCode}) on $when.');
    }
  }
  return messages;
}

/// Every conflicting pair among [all] schedules.
ConflictReport findAllConflicts(List<ScheduleEntry> all) {
  final pairs = <ConflictPair>[];
  final counts = {for (final t in [ConflictType.teacher, ConflictType.room, ConflictType.section]) t: 0};
  final typesById = <int, Set<ConflictType>>{};

  final byDay = <String, List<ScheduleEntry>>{};
  for (final s in all) {
    byDay.putIfAbsent(s.day, () => []).add(s);
  }
  for (final list in byDay.values) {
    list.sort((a, b) => a.startTime.compareTo(b.startTime));
    for (var i = 0; i < list.length; i++) {
      final a = list[i];
      for (var j = i + 1; j < list.length; j++) {
        final b = list[j];
        if (b.startTime.compareTo(a.endTime) >= 0) break; // sorted: nothing later can overlap a
        final types = conflictTypesBetween(teacherA: a.teacherId, roomA: a.roomId, sectionA: a.sectionId, b: b);
        if (types.isEmpty) continue;
        final first = a.id < b.id ? a : b;
        final second = a.id < b.id ? b : a;
        pairs.add(ConflictPair(
          a: first,
          b: second,
          types: types,
          messages: [for (final t in types) describeConflict(t, second)],
        ));
        for (final t in types) {
          counts[t] = counts[t]! + 1;
          typesById.putIfAbsent(a.id, () => {}).add(t);
          typesById.putIfAbsent(b.id, () => {}).add(t);
        }
      }
    }
  }
  pairs.sort((x, y) {
    final d = x.a.dayOrderValue.compareTo(y.a.dayOrderValue);
    return d != 0 ? d : x.overlapStart.compareTo(y.overlapStart);
  });
  return ConflictReport(pairs: pairs, counts: counts, typesById: typesById);
}

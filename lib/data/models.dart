import '../utils/time.dart';

enum ConflictType {
  teacher('Instructor'),
  room('Room'),
  section('Section'),
  student('Time overlap');

  const ConflictType(this.label);
  final String label;
}

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
String _str(Object? v) => v?.toString() ?? '';

class Subject {
  Subject.fromMap(Map<String, Object?> m)
      : id = _int(m['id']),
        code = _str(m['code']),
        name = _str(m['name']),
        lecUnits = _int(m['lec_units']),
        labUnits = _int(m['lab_units']),
        yearLevel = _str(m['year_level']);
  final int id;
  final String code;
  final String name;
  final int lecUnits;
  final int labUnits;

  /// The curriculum year the subject belongs to (e.g. "1st Year").
  final String yearLevel;

  int get units => lecUnits + labUnits;
  String get label => '$code – $name';
}

class Teacher {
  Teacher.fromMap(Map<String, Object?> m)
      : id = _int(m['id']),
        name = _str(m['name']),
        department = _str(m['department']),
        specialization = _str(m['specialization']),
        roomId = m['room_id'] == null ? null : _int(m['room_id']),
        hoursFrom = m['start_time'] == null ? '07:30' : _str(m['start_time']),
        hoursTo = m['end_time'] == null ? '16:00' : _str(m['end_time']);
  final int id;
  final String name;
  final String department;
  final String specialization;

  /// The instructor's fixed room: every class in their schedule meets here.
  final int? roomId;

  /// The instructor's fixed working hours ("HH:MM"): all of their time slots fall inside them.
  final String hoursFrom;
  final String hoursTo;

  String get hoursLabel => fmtRange(hoursFrom, hoursTo);
}

/// One fixed time slot in a instructor's weekly schedule (subject, day, time; the room is the
/// instructor's fixed room). A slot is available until it is assigned to a section.
class TeacherSlot {
  const TeacherSlot({
    required this.id,
    required this.teacherId,
    required this.teacherName,
    required this.subjectId,
    required this.subjectCode,
    required this.subjectName,
    required this.roomId,
    required this.roomNumber,
    required this.day,
    required this.startTime,
    required this.endTime,
    this.scheduleId,
    this.sectionId,
    this.sectionLabel,
  });

  final int id;
  final int teacherId;
  final String teacherName;
  final int subjectId;
  final String subjectCode;
  final String subjectName;
  final int? roomId;
  final String roomNumber;
  final String day;
  final String startTime;
  final String endTime;

  /// Set when the slot is taken: the schedule (class) using it and that class's section.
  final int? scheduleId;
  final int? sectionId;
  final String? sectionLabel;

  bool get isTaken => scheduleId != null;
  int get minutes => minutesOf(endTime) - minutesOf(startTime);
  String get label => '${shortDay(day)} ${fmtRange(startTime, endTime)} · $subjectCode';

  static int compare(TeacherSlot a, TeacherSlot b) {
    final d = dayOrder(a.day).compareTo(dayOrder(b.day));
    if (d != 0) return d;
    final t = a.startTime.compareTo(b.startTime);
    return t != 0 ? t : a.subjectCode.compareTo(b.subjectCode);
  }
}

/// New or edited teacher slots: one slot per selected day, all at the same time.
class SlotInput {
  const SlotInput({
    required this.teacherId,
    required this.subjectId,
    required this.days,
    required this.startTime,
    required this.endTime,
  });
  final int teacherId;
  final int subjectId;
  final List<String> days;
  final String startTime;
  final String endTime;
}

class Room {
  Room.fromMap(Map<String, Object?> m)
      : id = _int(m['id']),
        roomNumber = _str(m['room_number']),
        building = _str(m['building']),
        roomType = _str(m['room_type']),
        capacity = _int(m['capacity']);
  final int id;
  final String roomNumber;
  final String building;
  final String roomType;
  final int capacity;
  String get label => 'Room $roomNumber${building.isEmpty ? '' : ' ($building)'}';
}

/// "BSIT", "1st Year", "A" -> "BSIT 1-A".
String sectionLabelOf(Object? program, Object? yearLevel, Object? name) {
  final p = _str(program).trim(), y = _str(yearLevel).trim(), n = _str(name).trim();
  final year = RegExp(r'\d+').firstMatch(y)?.group(0);
  if (year == null) return [p, y, n].where((s) => s.isNotEmpty).join(' ');
  return '${p.isEmpty ? '' : '$p '}$year-$n';
}

class Section {
  Section.fromMap(Map<String, Object?> m)
      : id = _int(m['id']),
        program = _str(m['program']),
        yearLevel = _str(m['year_level']),
        name = _str(m['name']);
  final int id;
  final String program;
  final String yearLevel;
  final String name;
  String get label => sectionLabelOf(program, yearLevel, name);
}

class Student {
  Student.fromMap(Map<String, Object?> m)
      : id = _int(m['id']),
        studentNo = _str(m['student_no']),
        name = _str(m['name']),
        program = _str(m['program']),
        yearLevel = _str(m['year_level']);
  final int id;
  final String studentNo;
  final String name;
  final String program;
  final String yearLevel;
  String get label => '$name ($studentNo)';
  String get programYear => [program, yearLevel].where((s) => s.isNotEmpty).join(' · ');
}

/// One row of the v_schedules view: a schedule with every required display field.
class ScheduleEntry {
  ScheduleEntry({
    required this.id,
    required this.day,
    required this.startTime,
    required this.endTime,
    required this.subjectId,
    required this.subjectCode,
    required this.subjectName,
    required this.teacherId,
    required this.teacherName,
    required this.roomId,
    required this.roomNumber,
    required this.roomCapacity,
    required this.sectionId,
    required this.yearLevel,
    required this.sectionLabel,
    this.slotId = 0,
    this.conflicts = const [],
  });

  factory ScheduleEntry.fromMap(Map<String, Object?> m) => ScheduleEntry(
        id: _int(m['id']),
        slotId: _int(m['slot_id']),
        day: _str(m['day']),
        startTime: _str(m['start_time']),
        endTime: _str(m['end_time']),
        subjectId: _int(m['subject_id']),
        subjectCode: _str(m['subject_code']),
        subjectName: _str(m['subject_name']),
        teacherId: _int(m['teacher_id']),
        teacherName: _str(m['teacher_name']),
        roomId: _int(m['room_id']),
        roomNumber: _str(m['room_number']),
        roomCapacity: _int(m['room_capacity']),
        sectionId: _int(m['section_id']),
        yearLevel: _str(m['year_level']),
        sectionLabel: _str(m['section_label']),
      );

  final int id;

  /// The instructor's fixed time slot this class uses (its subject, day, time and room come from it).
  final int slotId;
  final String day;
  final String startTime;
  final String endTime;
  final int subjectId;
  final String subjectCode;
  final String subjectName;
  final int teacherId;
  final String teacherName;
  final int roomId;
  final String roomNumber;
  final int roomCapacity;
  final int sectionId;
  final String yearLevel;
  final String sectionLabel;
  final List<ConflictType> conflicts;

  int get dayOrderValue => dayOrder(day);
  int get minutes => minutesOf(endTime) - minutesOf(startTime);
  bool get hasConflict => conflicts.isNotEmpty;

  ScheduleEntry withConflicts(List<ConflictType> types) => ScheduleEntry(
        id: id,
        slotId: slotId,
        day: day,
        startTime: startTime,
        endTime: endTime,
        subjectId: subjectId,
        subjectCode: subjectCode,
        subjectName: subjectName,
        teacherId: teacherId,
        teacherName: teacherName,
        roomId: roomId,
        roomNumber: roomNumber,
        roomCapacity: roomCapacity,
        sectionId: sectionId,
        yearLevel: yearLevel,
        sectionLabel: sectionLabel,
        conflicts: types,
      );

  static int compare(ScheduleEntry a, ScheduleEntry b) {
    final d = a.dayOrderValue.compareTo(b.dayOrderValue);
    if (d != 0) return d;
    final t = a.startTime.compareTo(b.startTime);
    if (t != 0) return t;
    return a.sectionLabel.compareTo(b.sectionLabel);
  }
}

/// A class being created or edited, resolved from a teacher slot plus a section,
/// in the form the conflict module checks.
class ScheduleInput {
  const ScheduleInput({
    required this.subjectId,
    required this.teacherId,
    required this.roomId,
    required this.sectionId,
    required this.day,
    required this.startTime,
    required this.endTime,
  });

  final int subjectId;
  final int teacherId;
  final int roomId;
  final int sectionId;
  final String day;
  final String startTime;
  final String endTime;
}

class ScheduleFilter {
  const ScheduleFilter({
    this.query = '',
    this.teacherId,
    this.roomId,
    this.subjectId,
    this.sectionId,
    this.day,
  });

  final String query;
  final int? teacherId;
  final int? roomId;
  final int? subjectId;
  final int? sectionId;
  final String? day;

  bool get isEmpty =>
      query.isEmpty && teacherId == null && roomId == null && subjectId == null && sectionId == null && day == null;
}

/// A clash between a proposed schedule and one already stored.
class ConflictHit {
  const ConflictHit({required this.other, required this.types, required this.messages});
  final ScheduleEntry other;
  final List<ConflictType> types;
  final List<String> messages;
}

/// A pair of stored schedules that conflict.
class ConflictPair {
  const ConflictPair({required this.a, required this.b, required this.types, required this.messages});
  final ScheduleEntry a;
  final ScheduleEntry b;
  final List<ConflictType> types;
  final List<String> messages;

  String get overlapStart => a.startTime.compareTo(b.startTime) > 0 ? a.startTime : b.startTime;
  String get overlapEnd => a.endTime.compareTo(b.endTime) < 0 ? a.endTime : b.endTime;
}

class ConflictReport {
  const ConflictReport({required this.pairs, required this.counts, required this.typesById});
  final List<ConflictPair> pairs;
  final Map<ConflictType, int> counts;
  final Map<int, Set<ConflictType>> typesById;

  int get total => pairs.length;
  int count(ConflictType t) => counts[t] ?? 0;
}

class Stats {
  const Stats({
    required this.subjects,
    required this.teachers,
    required this.rooms,
    required this.sections,
    required this.students,
    required this.schedules,
    required this.conflicts,
  });
  final int subjects, teachers, rooms, sections, students, schedules;
  final ConflictReport conflicts;
}

enum PickStatus { available, picked, blocked, full }

/// One subject taught by one teacher to one section block, with all of its meetings.
class ClassOffering {
  ClassOffering({
    required this.subjectId,
    required this.subjectCode,
    required this.subjectName,
    required this.teacherId,
    required this.teacherName,
    required this.sectionId,
    required this.sectionLabel,
    required this.yearLevel,
    this.units = 0,
  });

  final int subjectId;
  final String subjectCode;
  final String subjectName;
  final int teacherId;
  final String teacherName;
  final int sectionId;
  final String sectionLabel;

  /// The section's year level (e.g. "1st Year").
  final String yearLevel;

  /// Units of the subject (lecture + laboratory).
  final int units;
  final List<ScheduleEntry> meetings = [];
  int capacity = 0;
  int enrolled = 0;
  PickStatus status = PickStatus.available;
  String reason = '';

  String get key => classKey(subjectId, teacherId, sectionId);
}

String classKey(int subjectId, int teacherId, int sectionId) => '$subjectId-$teacherId-$sectionId';

/// A class a student has picked.
class PickedClass {
  PickedClass({
    required this.enrollmentId,
    required this.subjectId,
    required this.subjectCode,
    required this.subjectName,
    required this.teacherId,
    required this.teacherName,
    required this.sectionId,
    required this.sectionLabel,
    required this.meetings,
    this.units = 0,
  });

  final int enrollmentId;
  final int subjectId;
  final String subjectCode;
  final String subjectName;
  final int teacherId;
  final String teacherName;
  final int sectionId;
  final String sectionLabel;
  final List<ScheduleEntry> meetings;
  final int units;

  String get key => classKey(subjectId, teacherId, sectionId);
}

class StudentSchedule {
  const StudentSchedule({required this.student, required this.classes, required this.meetings});
  final Student student;
  final List<PickedClass> classes;

  /// Every meeting of every picked class; overlapping ones carry [ConflictType.student].
  final List<ScheduleEntry> meetings;

  int get minutes => meetings.fold(0, (n, m) => n + m.minutes);
  int get units => classes.fold(0, (n, c) => n + c.units);
  int get overlaps => meetings.where((m) => m.hasConflict).length;
}

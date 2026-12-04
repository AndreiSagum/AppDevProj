import '../utils/time.dart';
import 'backend.dart';

/// Tables in delete order (children first).
const List<String> kDataTables = [
  'enrollments',
  'students',
  'schedules',
  'teacher_slots',
  'teachers',
  'subjects',
  'rooms',
  'sections',
];

Future<void> clearAllData(Backend db) async {
  for (final t in kDataTables) {
    await db.deleteAll(t);
  }
}

typedef _Period = (String, String);

/// Sample BSIT data for the 1st semester.
///
/// The app loads only the starter records: the BSIT subjects, the rooms and the block sections.
/// People (instructors and students) are entered by the user, so instructor schedules, classes
/// and picks start empty. [withPeople] also adds fictional instructors and students with a full
/// timetable; the tests use it.
///
/// With [withPeople]: every instructor has a fixed room, fixed working hours and a weekly schedule of slots.
/// Lecture-only subjects meet twice a week (MW or TTh) for 1.5 hours; subjects with a
/// laboratory meet once for a 1.5-hour lecture and once for a 3-hour lab. The block sections
/// (BSIT 1-A ... 4-A) have taken their slots without clashes, and every instructor still has one
/// open class for another section. On Saturday, BSIT 1-A took PE 1 and NSTP 1 at overlapping
/// times, so the conflict module has a section conflict to show.
Future<void> insertSampleData(Backend db, {bool withPeople = false}) async {
  Future<List<int>> insertAll(String table, List<String> cols, List<List<Object>> rows) =>
      db.insert(table, [for (final r in rows) {for (var i = 0; i < cols.length; i++) cols[i]: r[i]}]);

  // Subjects: code, descriptive title, lecture units, laboratory units, year level.
  const subjectRows = [
    ('CC 101', 'Introduction to Computing', 2, 1, '1st Year'),
    ('CC 102', 'Computer Programming 1', 2, 1, '1st Year'),
    ('GE 4', 'Mathematics in the Modern World', 3, 0, '1st Year'),
    ('GE 5', 'Purposive Communication', 3, 0, '1st Year'),
    ('PE 1', 'Physical Fitness', 2, 0, '1st Year'),
    ('NSTP 1', 'National Service Training Program 1', 3, 0, '1st Year'),
    ('CC 104', 'Data Structures and Algorithms', 2, 1, '2nd Year'),
    ('CC 105', 'Information Management', 2, 1, '2nd Year'),
    ('IT 211', 'Discrete Mathematics', 3, 0, '2nd Year'),
    ('IT 212', 'Platform Technologies', 2, 1, '2nd Year'),
    ('GE 8', 'Ethics', 3, 0, '2nd Year'),
    ('IT 311', 'Integrative Programming and Technologies 1', 2, 1, '3rd Year'),
    ('IT 312', 'Systems Integration and Architecture 1', 2, 1, '3rd Year'),
    ('IT 313', 'Information Assurance and Security 1', 2, 1, '3rd Year'),
    ('IT 314', 'Quantitative Methods', 3, 0, '3rd Year'),
    ('IT 411', 'Capstone Project and Research 2', 3, 0, '4th Year'),
    ('IT 412', 'Systems Administration and Maintenance', 2, 1, '4th Year'),
    ('IT 413', 'Social and Professional Issues', 3, 0, '4th Year'),
  ];
  final subjectIds = await insertAll('subjects', ['code', 'name', 'lec_units', 'lab_units', 'year_level', 'description'], [
    for (final s in subjectRows) [s.$1, s.$2, s.$3, s.$4, s.$5, 'BSIT ${s.$5}, 1st Semester'],
  ]);
  final subject = {for (var i = 0; i < subjectRows.length; i++) subjectRows[i].$1: subjectIds[i]};
  final hasLab = {for (final s in subjectRows) s.$1: s.$4 > 0};

  // Rooms
  final roomRows = <List<Object>>[
    ['CL 1', 'IT Building', 'Computer Lab', 40],
    ['CL 2', 'IT Building', 'Computer Lab', 40],
    ['CL 3', 'IT Building', 'Computer Lab', 40],
    ['CL 4', 'IT Building', 'Computer Lab', 40],
    ['IT 201', 'IT Building', 'Lecture Room', 45],
    ['IT 202', 'IT Building', 'Lecture Room', 45],
    ['GE 101', 'General Education Building', 'Lecture Room', 50],
    ['AVR', 'Administration Building', 'Audio-Visual Room', 120],
    ['GYM', 'Sports Complex', 'Gymnasium', 200],
  ];
  final roomIds = await insertAll('rooms', ['room_number', 'building', 'room_type', 'capacity'], roomRows);
  final room = {for (var i = 0; i < roomRows.length; i++) roomRows[i][0] as String: roomIds[i]};

  // Block sections and the subjects each one takes on weekdays (PE 1 / NSTP 1 are on Saturday).
  const sectionRows = [
    ('1st Year', 'A', ['CC 101', 'CC 102', 'GE 4', 'GE 5']),
    ('1st Year', 'B', ['CC 101', 'CC 102', 'GE 4', 'GE 5']),
    ('2nd Year', 'A', ['CC 104', 'CC 105', 'IT 211', 'IT 212', 'GE 8']),
    ('2nd Year', 'B', ['CC 104', 'CC 105', 'IT 211', 'IT 212', 'GE 8']),
    ('3rd Year', 'A', ['IT 311', 'IT 312', 'IT 313', 'IT 314']),
    ('4th Year', 'A', ['IT 411', 'IT 412', 'IT 413']),
  ];
  final sectionIds = await insertAll('sections', ['program', 'year_level', 'name'], [
    for (final s in sectionRows) ['BSIT', s.$1, s.$2],
  ]);

  // Instructors and students are entered by the user.
  if (!withPeople) return;

  // Instructors: fixed room, fixed working hours and the subjects they handle.
  const teacherRows = [
    (name: 'Ricardo Dela Cruz', dept: 'CICS', spec: 'Programming', room: 'CL 1',
        from: '07:30', to: '16:30', subjects: ['CC 102', 'IT 311']),
    (name: 'Angela Bautista', dept: 'CICS', spec: 'Information Systems', room: 'CL 2',
        from: '07:30', to: '16:30', subjects: ['CC 101', 'CC 105']),
    (name: 'Marvin Soriano', dept: 'CICS', spec: 'Algorithms', room: 'CL 3',
        from: '09:00', to: '18:00', subjects: ['CC 104', 'IT 312']),
    (name: 'Kristine Villareal', dept: 'CICS', spec: 'Networking and Security', room: 'CL 4',
        from: '10:30', to: '19:30', subjects: ['IT 212', 'IT 313', 'IT 412']),
    (name: 'Jerome Pascual', dept: 'CAS', spec: 'Discrete Mathematics', room: 'IT 201',
        from: '07:30', to: '16:30', subjects: ['GE 4', 'IT 211', 'IT 314']),
    (name: 'Dennis Navarro', dept: 'CICS', spec: 'Research', room: 'IT 202',
        from: '09:00', to: '18:00', subjects: ['IT 411']),
    (name: 'Patricia Gomez', dept: 'CAS', spec: 'Communication and Ethics', room: 'GE 101',
        from: '07:30', to: '16:30', subjects: ['GE 5', 'GE 8', 'IT 413']),
    (name: 'Lea Ramirez', dept: 'CAS', spec: 'Physical Fitness', room: 'GYM',
        from: '07:30', to: '12:00', subjects: ['PE 1']),
    (name: 'Noel Castro', dept: 'CAS', spec: 'Civic Welfare Training Service', room: 'AVR',
        from: '07:30', to: '16:30', subjects: ['NSTP 1']),
  ];
  final teacherIds = await insertAll('teachers', ['name', 'department', 'specialization', 'room_id', 'start_time', 'end_time'], [
    for (final t in teacherRows) [t.name, t.dept, t.spec, room[t.room]!, t.from, t.to],
  ]);
  final teacherOf = <String, int>{
    for (var i = 0; i < teacherRows.length; i++)
      for (final code in teacherRows[i].subjects) code: i,
  };

  // Instructors' fixed slots. `section` is the index of the section that took it (null = open).
  final slots = <({String code, String day, String start, String end, int? section})>[];
  final busy = <String, List<(String, String, String)>>{}; // 't<i>' / 's<i>' -> (day, start, end)
  bool free(String who, String day, _Period p) =>
      !(busy[who] ?? const []).any((b) => b.$1 == day && timesOverlap(b.$2, b.$3, p.$1, p.$2));
  void add(String code, String day, _Period p, int? section) {
    slots.add((code: code, day: day, start: p.$1, end: p.$2, section: section));
    (busy['t${teacherOf[code]}'] ??= []).add((day, p.$1, p.$2));
    if (section != null) (busy['s$section'] ??= []).add((day, p.$1, p.$2));
  }

  /// The first period and days (from [dayOptions]) when the instructor of [code] and [section] are free.
  void place(String code, int? section, List<List<String>> dayOptions, List<_Period> periods) {
    final t = teacherRows[teacherOf[code]!];
    for (final p in periods) {
      if (p.$1.compareTo(t.from) < 0 || p.$2.compareTo(t.to) > 0) continue;
      for (final days in dayOptions) {
        if (days.every((d) => free('t${teacherOf[code]}', d, p) && (section == null || free('s$section', d, p)))) {
          for (final d in days) {
            add(code, d, p, section);
          }
          return;
        }
      }
    }
    throw StateError('No free time for $code');
  }

  /// One class of [code]: a lecture pair (MW / TTh), or a lecture plus a 3-hour laboratory.
  void placeClass(String code, int? section) {
    if (hasLab[code]!) {
      place(code, section, const [['Monday'], ['Tuesday'], ['Wednesday'], ['Thursday']], kLecturePeriods);
      place(code, section, const [['Friday'], ['Thursday'], ['Wednesday'], ['Tuesday'], ['Monday']], kLabBlocks);
    } else {
      place(code, section, const [['Monday', 'Wednesday'], ['Tuesday', 'Thursday']], kLecturePeriods);
    }
  }

  // Saturday: PE 1 and NSTP 1 for the first-year blocks. BSIT 1-A took two overlapping slots.
  add('PE 1', 'Saturday', ('07:30', '09:00'), 0);
  add('NSTP 1', 'Saturday', ('07:30', '10:30'), 0);
  add('PE 1', 'Saturday', ('10:30', '12:00'), 1);
  add('NSTP 1', 'Saturday', ('13:30', '16:30'), 1);
  add('PE 1', 'Saturday', ('09:00', '10:30'), null);
  add('NSTP 1', 'Saturday', ('10:30', '13:30'), null);

  // Weekdays: every block's subjects, then one open class per instructor (for another block).
  for (var si = 0; si < sectionRows.length; si++) {
    for (final code in sectionRows[si].$3) {
      placeClass(code, si);
    }
  }
  for (final t in teacherRows) {
    if (t.room != 'GYM' && t.room != 'AVR') placeClass(t.subjects.first, null);
  }

  final slotIds = await insertAll('teacher_slots', ['teacher_id', 'subject_id', 'day', 'start_time', 'end_time'], [
    for (final s in slots) [teacherIds[teacherOf[s.code]!], subject[s.code]!, s.day, s.start, s.end],
  ]);
  await insertAll('schedules', ['slot_id', 'section_id'], [
    for (var i = 0; i < slots.length; i++)
      if (slots[i].section case final section?) [slotIds[i], sectionIds[section]],
  ]);

  // Students; a few have already enlisted in their block's classes.
  final studentIds = await insertAll('students', ['student_no', 'name', 'program', 'year_level'], [
    ['2026-00001', 'Andrea Lim', 'BSIT', '1st Year'],
    ['2026-00002', 'Miguel Torres', 'BSIT', '1st Year'],
    ['2025-00003', 'Sofia Navarro', 'BSIT', '2nd Year'],
    ['2025-00004', 'Gabriel Castillo', 'BSIT', '2nd Year'],
    ['2024-00005', 'Isabel Fernandez', 'BSIT', '3rd Year'],
    ['2023-00006', 'Daniel Bautista', 'BSIT', '4th Year'],
  ]);
  List<Object> pick(int student, String code, int section) =>
      [student, subject[code]!, teacherIds[teacherOf[code]!], sectionIds[section]];
  await insertAll('enrollments', ['student_id', 'subject_id', 'teacher_id', 'section_id'], [
    pick(studentIds[0], 'CC 101', 0),
    pick(studentIds[0], 'CC 102', 0),
    pick(studentIds[0], 'GE 4', 0),
    pick(studentIds[3], 'CC 104', 2),
    pick(studentIds[3], 'IT 211', 2),
  ]);
}

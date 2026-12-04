/// Definitions for the master-data record types (subjects, instructors, rooms, sections, students).
/// Shared by the repository (validation, usage counts) and the generic Records screen (table + form).
library;

import 'models.dart';

/// `room` is a dropdown of the rooms (the value stored is the room id); `time` is an "HH:MM" time.
enum FieldKind { text, integer, choice, multiline, room, time }

class FieldDef {
  const FieldDef(
    this.key,
    this.label, {
    this.kind = FieldKind.text,
    this.required = false,
    this.maxLength = 100,
    this.min = 0,
    this.max = 1000,
    this.defaultValue,
    this.options = const [],
    this.optionLabels = const {},
    this.hint,
    this.showInTable = true,
  });

  final String key;
  final String label;
  final FieldKind kind;
  final bool required;
  final int maxLength;
  final int min;
  final int max;
  final Object? defaultValue;
  final List<String> options;

  /// Full names shown next to short option values, e.g. CICS -> College of Informatics and Computing Studies.
  final Map<String, String> optionLabels;
  final String? hint;
  final bool showInTable;
}

/// College year levels.
const List<String> kYearLevels = ['1st Year', '2nd Year', '3rd Year', '4th Year'];

/// Colleges an instructor can belong to (stored as the short code).
const Map<String, String> kDepartments = {
  'CICS': 'College of Informatics and Computing Studies',
  'CAS': 'College of Arts and Sciences',
  'COA': 'College of Accountancy',
};

/// The degree program sections and students belong to.
const String kDefaultProgram = 'BSIT';

enum EntityKind {
  subjects(
    table: 'subjects',
    title: 'Subjects',
    singular: 'Subject',
    intro: 'BSIT curriculum subjects with their lecture and laboratory units.',
    orderBy: 'year_level, code',
    searchColumns: ['code', 'name', 'year_level', 'description'],
    duplicateMessage: 'A subject with this subject code already exists.',
    scheduleColumn: 'subject_id',
    uniqueColumns: ['code'],
    fields: [
      FieldDef('code', 'Subject Code', required: true, maxLength: 20, hint: 'e.g. CC 102'),
      FieldDef('name', 'Descriptive Title', required: true, hint: 'e.g. Computer Programming 1'),
      FieldDef('lec_units', 'Lec Units', kind: FieldKind.integer, max: 6, defaultValue: 3),
      FieldDef('lab_units', 'Lab Units', kind: FieldKind.integer, max: 6, defaultValue: 0),
      FieldDef('year_level', 'Year Level', kind: FieldKind.choice, defaultValue: '1st Year', options: kYearLevels),
      FieldDef('description', 'Description', kind: FieldKind.multiline, maxLength: 255, showInTable: false),
    ],
  ),
  teachers(
    table: 'teachers',
    title: 'Instructors',
    singular: 'Instructor',
    intro: 'Faculty records. Each instructor has a fixed room and fixed working hours; their weekly time slots '
        '(Instructor Schedules) must fit inside those hours.',
    orderBy: 'name',
    searchColumns: ['name', 'department', 'specialization'],
    duplicateMessage: 'An instructor with this name already exists.',
    scheduleColumn: 'teacher_id',
    uniqueColumns: ['name'],
    fields: [
      FieldDef('name', 'Instructor Name', required: true, hint: 'e.g. Juan Dela Cruz'),
      FieldDef('department', 'Department',
          kind: FieldKind.choice, defaultValue: 'CICS', options: ['CICS', 'CAS', 'COA'], optionLabels: kDepartments),
      FieldDef('specialization', 'Specialization', showInTable: false),
      FieldDef('room_id', 'Fixed Room', kind: FieldKind.room, required: true),
      FieldDef('start_time', 'Hours From', kind: FieldKind.time, required: true, defaultValue: '07:30'),
      FieldDef('end_time', 'Hours To', kind: FieldKind.time, required: true, defaultValue: '16:30'),
    ],
  ),
  rooms(
    table: 'rooms',
    title: 'Rooms',
    singular: 'Room',
    intro: 'Lecture rooms, computer laboratories and other venues.',
    orderBy: 'room_number',
    searchColumns: ['room_number', 'building', 'room_type'],
    duplicateMessage: 'A room with this room number already exists.',
    scheduleColumn: 'room_id',
    uniqueColumns: ['room_number'],
    fields: [
      FieldDef('room_number', 'Room Number', required: true, maxLength: 30, hint: 'e.g. CL 1'),
      FieldDef('building', 'Building', hint: 'e.g. IT Building'),
      FieldDef('room_type', 'Room Type',
          kind: FieldKind.choice,
          defaultValue: 'Lecture Room',
          options: ['Lecture Room', 'Computer Lab', 'Laboratory', 'Gymnasium', 'Audio-Visual Room', 'Other']),
      FieldDef('capacity', 'Capacity', kind: FieldKind.integer, defaultValue: 40),
    ],
  ),
  sections(
    table: 'sections',
    title: 'Year Levels / Sections',
    singular: 'Section',
    intro: 'Block sections by program and year level, e.g. BSIT 1-A.',
    orderBy: 'program, year_level, name',
    searchColumns: ['program', 'year_level', 'name'],
    duplicateMessage: 'This program, year level and section already exists.',
    scheduleColumn: 'section_id',
    uniqueColumns: ['program', 'year_level', 'name'],
    fields: [
      FieldDef('program', 'Program', required: true, maxLength: 20, defaultValue: kDefaultProgram, hint: 'e.g. BSIT'),
      FieldDef('year_level', 'Year Level', kind: FieldKind.choice, defaultValue: '1st Year', options: kYearLevels),
      FieldDef('name', 'Section', required: true, maxLength: 20, hint: 'e.g. A'),
    ],
  ),
  students(
    table: 'students',
    title: 'Students',
    singular: 'Student',
    intro: 'Students enlist in classes from the instructors’ schedules.',
    orderBy: 'name',
    searchColumns: ['student_no', 'name', 'program', 'year_level'],
    duplicateMessage: 'A student with this student number already exists.',
    // For students the count column is "classes picked", and deleting also removes their picks.
    uniqueColumns: ['student_no'],
    fields: [
      FieldDef('student_no', 'Student No.', required: true, maxLength: 30, hint: 'e.g. 2026-00007'),
      FieldDef('name', 'Student Name', required: true, hint: 'e.g. Juan Dela Cruz'),
      FieldDef('program', 'Program', required: true, maxLength: 20, defaultValue: kDefaultProgram),
      FieldDef('year_level', 'Year Level', kind: FieldKind.choice, defaultValue: '1st Year', options: kYearLevels),
    ],
  );

  const EntityKind({
    required this.table,
    required this.title,
    required this.singular,
    required this.intro,
    required this.orderBy,
    required this.searchColumns,
    required this.duplicateMessage,
    required this.fields,
    this.scheduleColumn,
    required this.uniqueColumns,
  });

  final String table;
  final String title;
  final String singular;
  final String intro;
  final String orderBy;
  final List<String> searchColumns;
  final String duplicateMessage;
  final List<FieldDef> fields;
  final String? scheduleColumn;

  /// Columns that together must be unique (ignoring case).
  final List<String> uniqueColumns;


  /// Short display name for one row, used in confirmations.
  String nameOf(Map<String, Object?> row) => switch (this) {
        EntityKind.subjects => '${row['code']} – ${row['name']}',
        EntityKind.rooms => 'Room ${row['room_number']}',
        EntityKind.sections => sectionLabelOf(row['program'], row['year_level'], row['name']),
        _ => '${row['name']}',
      };
}

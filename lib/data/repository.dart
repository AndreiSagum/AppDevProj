import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/conflicts.dart';
import '../logic/enrollment.dart';
import '../utils/time.dart';
import 'backend.dart';
import 'entities.dart';
import 'models.dart';
import 'seed.dart';

/// A user-facing error (validation, duplicate, record in use, database unreachable...).
class RepoException implements Exception {
  RepoException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Thrown when saving a schedule that conflicts and `force` was not set.
class ScheduleConflictException extends RepoException {
  ScheduleConflictException(this.conflicts) : super('This schedule conflicts with existing schedules.');
  final List<ConflictHit> conflicts;
}

const List<String> _allTables = [...kDataTables, 'settings'];

/// Every table read in one go. The data set of a school timetable is small, so screens query
/// this copy instead of making a database request for each list.
class _Snapshot {
  _Snapshot(this.tables) {
    subjects = _byId('subjects');
    teachers = _byId('teachers');
    rooms = _byId('rooms');
    sections = _byId('sections');
    students = _byId('students');
    settings = {for (final r in tables['settings']!) '${r['key']}': '${r['value'] ?? ''}'};
    final scheduleBySlot = {for (final s in tables['schedules']!) _id(s['slot_id']): s};
    slots = [
      for (final sl in tables['teacher_slots']!) ?_slot(sl, scheduleBySlot[_id(sl['id'])]),
    ]..sort(TeacherSlot.compare);
    final slotById = {for (final s in slots) s.id: s};
    schedules = [
      for (final s in tables['schedules']!)
        if (_join(s, slotById[_id(s['slot_id'])]) case final row?) ScheduleEntry.fromMap(row),
    ]..sort(ScheduleEntry.compare);
  }

  final Map<String, List<Map<String, Object?>>> tables;
  late final Map<int, Map<String, Object?>> subjects, teachers, rooms, sections, students;
  late final Map<String, String> settings;

  /// Every instructor's fixed slots, with the section that took each one (if any).
  late final List<TeacherSlot> slots;

  /// Same columns as the v_schedules view.
  late final List<ScheduleEntry> schedules;

  Map<int, Map<String, Object?>> _byId(String t) => {for (final r in tables[t]!) _id(r['id']): r};

  TeacherSlot? _slot(Map<String, Object?> sl, Map<String, Object?>? schedule) {
    final t = teachers[_id(sl['teacher_id'])];
    final sub = subjects[_id(sl['subject_id'])];
    if (t == null || sub == null) return null;
    final roomId = t['room_id'] == null ? null : _id(t['room_id']);
    final sec = schedule == null ? null : sections[_id(schedule['section_id'])];
    return TeacherSlot(
      id: _id(sl['id']),
      teacherId: _id(t['id']),
      teacherName: '${t['name']}',
      subjectId: _id(sub['id']),
      subjectCode: '${sub['code']}',
      subjectName: '${sub['name']}',
      roomId: roomId,
      roomNumber: '${rooms[roomId]?['room_number'] ?? '-'}',
      day: '${sl['day']}',
      startTime: '${sl['start_time']}',
      endTime: '${sl['end_time']}',
      scheduleId: schedule == null ? null : _id(schedule['id']),
      sectionId: sec == null ? null : _id(sec['id']),
      sectionLabel: sec == null ? null : sectionLabelOf(sec['program'], sec['year_level'], sec['name']),
    );
  }

  Map<String, Object?>? _join(Map<String, Object?> s, TeacherSlot? slot) {
    final sec = sections[_id(s['section_id'])];
    if (slot == null || sec == null) return null;
    final room = rooms[slot.roomId];
    return {
      'id': s['id'],
      'slot_id': slot.id,
      'day': slot.day,
      'start_time': slot.startTime,
      'end_time': slot.endTime,
      'subject_id': slot.subjectId,
      'subject_code': slot.subjectCode,
      'subject_name': slot.subjectName,
      'teacher_id': slot.teacherId,
      'teacher_name': slot.teacherName,
      'room_id': slot.roomId ?? 0,
      'room_number': slot.roomNumber,
      'building': room?['building'],
      'room_capacity': room?['capacity'] ?? 0,
      'section_id': sec['id'],
      'year_level': sec['year_level'],
      'section_label': sectionLabelOf(sec['program'], sec['year_level'], sec['name']),
    };
  }
}

int _id(Object? v) => (v as num?)?.toInt() ?? 0;
String _lower(Object? v) => (v ?? '').toString().trim().toLowerCase();
int _compareText(Object? a, Object? b) => _lower(a).compareTo(_lower(b));

/// All data access. Widgets listen to it and reload whenever data changes,
/// here or (through realtime events) on another device.
class Repository extends ChangeNotifier {
  Repository(this.backend, {this.maxAge = const Duration(seconds: 30)}) {
    _remote = backend.remoteChanges.listen((_) {
      _remoteTimer?.cancel();
      _remoteTimer = Timer(const Duration(milliseconds: 400), _changed);
    });
  }

  final Backend backend;

  /// How long a loaded copy of the data is reused before it is read again.
  final Duration maxAge;

  /// The last failure to load the data (shown as a banner with a Retry button), or null.
  final ValueNotifier<String?> connectionError = ValueNotifier(null);

  Future<_Snapshot>? _cache;
  DateTime _cachedAt = DateTime.fromMillisecondsSinceEpoch(0);
  StreamSubscription<void>? _remote;
  Timer? _remoteTimer;

  Future<_Snapshot> _data({bool fresh = false}) {
    final cached = _cache;
    if (cached != null && !fresh && DateTime.now().difference(_cachedAt) < maxAge) return cached;
    _cachedAt = DateTime.now();
    final load = _load();
    _cache = load;
    load.then<void>(
      (_) => connectionError.value = null,
      onError: (Object e) {
        if (identical(_cache, load)) _cache = null;
        connectionError.value = e.toString();
      },
    );
    return load;
  }

  Future<_Snapshot> _load() async {
    try {
      final rows = await Future.wait(_allTables.map(backend.selectAll));
      return _Snapshot({for (var i = 0; i < _allTables.length; i++) _allTables[i]: rows[i]});
    } on BackendException catch (e) {
      throw RepoException(e.message);
    }
  }

  /// Data changed: drop the cached copy and tell the screens to reload.
  void _changed() {
    _cache = null;
    notifyListeners();
  }

  /// Reads everything from the database again.
  void refresh() => _changed();

  /// Runs a write, turning database errors into readable messages.
  Future<T> _write<T>(Future<T> Function() body, {String? duplicate}) async {
    try {
      return await body();
    } on BackendException catch (e) {
      if (e.isDuplicate) throw RepoException(duplicate ?? 'That record already exists.');
      if (e.isStillReferenced) throw RepoException('This record is still used by other records.');
      throw RepoException(e.message);
    }
  }

  @override
  void dispose() {
    _remote?.cancel();
    _remoteTimer?.cancel();
    connectionError.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Master data (generic CRUD for subjects, instructors, rooms, sections, students)
  // ---------------------------------------------------------------------------

  /// Classes using each record (for students: classes they picked).
  Map<int, int> _usage(EntityKind kind, _Snapshot d) {
    final counts = <int, int>{};
    void add(int id) => counts[id] = (counts[id] ?? 0) + 1;
    if (kind == EntityKind.students) {
      for (final e in d.tables['enrollments']!) {
        add(_id(e['student_id']));
      }
    } else {
      for (final s in d.schedules) {
        add(switch (kind) {
          EntityKind.subjects => s.subjectId,
          EntityKind.teachers => s.teacherId,
          EntityKind.rooms => s.roomId,
          _ => s.sectionId,
        });
      }
    }
    return counts;
  }

  /// Rows of [kind] with a `usage_count` column (classes using it, or classes picked for students).
  /// Room fields also get a `<field>_label` column with the room number.
  Future<List<Map<String, Object?>>> listRecords(EntityKind kind, {String query = ''}) async {
    final d = await _data();
    final usage = _usage(kind, d);
    final roomFields = kind.fields.where((f) => f.kind == FieldKind.room).map((f) => f.key).toList();
    final q = query.trim().toLowerCase();
    final order = kind.orderBy.split(',').map((c) => c.trim()).toList();
    return [
      for (final r in d.tables[kind.table]!)
        if (q.isEmpty || kind.searchColumns.any((c) => _lower(r[c]).contains(q)))
          {
            ...r,
            'usage_count': usage[_id(r['id'])] ?? 0,
            for (final f in roomFields) '${f}_label': d.rooms[_id(r[f])]?['room_number'] ?? '',
          },
    ]..sort((a, b) {
        for (final c in order) {
          final x = _compareText(a[c], b[c]);
          if (x != 0) return x;
        }
        return _id(a['id']).compareTo(_id(b['id']));
      });
  }

  Future<void> saveRecord(EntityKind kind, int? id, Map<String, Object?> input) async {
    final d = await _data(fresh: true);
    final values = _validate(kind, input, d);
    String uniqueKey(Map<String, Object?> r) => kind.uniqueColumns.map((c) => _lower(r[c])).join('\u0000');
    if (d.tables[kind.table]!.any((r) => _id(r['id']) != id && uniqueKey(r) == uniqueKey(values))) {
      throw RepoException(kind.duplicateMessage);
    }
    if (kind == EntityKind.teachers && id != null) {
      _checkTeacherRoomChange(d, id, values['room_id'] as int?);
      _checkTeacherHoursChange(d, id, values['start_time'] as String, values['end_time'] as String);
    }
    await _write(() async {
      if (id == null) {
        await backend.insert(kind.table, [values]);
      } else if (!await backend.update(kind.table, id, values)) {
        throw RepoException('${kind.singular} not found.');
      }
    }, duplicate: kind.duplicateMessage);
    _changed();
  }

  /// A instructor's new fixed room must be free at every one of their slot times.
  void _checkTeacherRoomChange(_Snapshot d, int teacherId, int? roomId) {
    final current = d.teachers[teacherId];
    if (current == null || roomId == null || _id(current['room_id']) == roomId) return;
    final others = d.slots.where((s) => s.teacherId != teacherId);
    final messages = <String>{
      for (final s in d.slots.where((s) => s.teacherId == teacherId))
        ...findSlotConflicts(
          teacherId: teacherId,
          teacherName: '${current['name']}',
          roomId: roomId,
          day: s.day,
          startTime: s.startTime,
          endTime: s.endTime,
          existing: others,
        ),
    };
    if (messages.isNotEmpty) {
      throw RepoException('That room is not free during all of this instructor\'s slots. ${messages.join(' ')}');
    }
  }

  Future<void> deleteRecord(EntityKind kind, int id) async {
    final d = await _data(fresh: true);
    final row = d.tables[kind.table]!.where((r) => _id(r['id']) == id).firstOrNull;
    if (row == null) throw RepoException('${kind.singular} not found.');
    String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
    final blocker = switch (kind) {
      EntityKind.subjects => (
          d.slots.where((s) => s.subjectId == id).length,
          'instructor schedule slot',
          'Remove those slots in Instructor Schedules first.',
        ),
      EntityKind.teachers => (
          d.schedules.where((s) => s.teacherId == id).length,
          'class',
          'Remove those classes from the Schedules page first.',
        ),
      EntityKind.rooms => (
          d.teachers.values.where((t) => _id(t['room_id']) == id).length,
          'instructor (as their fixed room)',
          'Give those instructors another fixed room first.',
        ),
      EntityKind.sections => (
          d.schedules.where((s) => s.sectionId == id).length,
          'class',
          'Remove those classes from the Schedules page first.',
        ),
      EntityKind.students => (0, '', ''),
    };
    final (used, what, fix) = blocker;
    if (used > 0) {
      throw RepoException('Cannot delete ${kind.nameOf(row)}: it is used by ${plural(used, what)}. $fix');
    }
    final pickColumn = switch (kind) {
      EntityKind.students => 'student_id',
      EntityKind.subjects => 'subject_id',
      EntityKind.teachers => 'teacher_id',
      EntityKind.sections => 'section_id',
      EntityKind.rooms => null,
    };
    await _write(() async {
      // The database cascades these too; deleting them first keeps every backend consistent.
      if (pickColumn != null) await backend.delete('enrollments', {pickColumn: id});
      if (kind == EntityKind.teachers) await backend.delete('teacher_slots', {'teacher_id': id});
      await backend.delete(kind.table, {'id': id});
    });
    _changed();
  }

  Map<String, Object?> _validate(EntityKind kind, Map<String, Object?> input, _Snapshot d) {
    final out = <String, Object?>{};
    final errors = <String>[];
    for (final f in kind.fields) {
      final raw = input[f.key];
      if (f.kind == FieldKind.room) {
        final roomId = int.tryParse(raw?.toString() ?? '');
        if (roomId == null || !d.rooms.containsKey(roomId)) {
          if (f.required) errors.add('${f.label} is required.');
          out[f.key] = null;
        } else {
          out[f.key] = roomId;
        }
      } else if (f.kind == FieldKind.integer) {
        final text = raw?.toString().trim() ?? '';
        if (text.isEmpty) {
          if (f.required) errors.add('${f.label} is required.');
          out[f.key] = f.defaultValue ?? 0;
          continue;
        }
        final n = int.tryParse(text);
        if (n == null || n < f.min || n > f.max) {
          errors.add('${f.label} must be a whole number from ${f.min} to ${f.max}.');
        }
        out[f.key] = n;
      } else if (f.kind == FieldKind.time) {
        final v = raw?.toString().trim() ?? '';
        final value = v.isEmpty ? '${f.defaultValue ?? ''}' : v;
        if (!kTimePattern.hasMatch(value)) errors.add('${f.label} must be a time.');
        out[f.key] = value;
      } else {
        final v = raw?.toString().trim() ?? '';
        if (f.required && v.isEmpty) errors.add('${f.label} is required.');
        if (v.length > f.maxLength) errors.add('${f.label} must be at most ${f.maxLength} characters.');
        var value = v.isEmpty ? '${f.defaultValue ?? ''}' : v;
        if (f.kind == FieldKind.choice && f.options.isNotEmpty && value.isNotEmpty) {
          final match = f.options.where((o) => o.toLowerCase() == value.toLowerCase()).firstOrNull;
          if (match == null) {
            errors.add('${f.label} must be one of: ${f.options.join(', ')}.');
          } else {
            value = match;
          }
        }
        out[f.key] = value;
      }
    }
    // Working hours: "to" must be later than "from".
    if (out['start_time'] case final String from? when kTimePattern.hasMatch(from)) {
      if (out['end_time'] case final String to? when kTimePattern.hasMatch(to) && to.compareTo(from) <= 0) {
        errors.add('Hours To must be later than Hours From.');
      }
    }
    if (errors.isNotEmpty) throw RepoException(errors.join(' '));
    return out;
  }

  /// A instructor's new working hours must still contain every one of their time slots.
  void _checkTeacherHoursChange(_Snapshot d, int teacherId, String from, String to) {
    final outside = [
      for (final s in d.slots)
        if (s.teacherId == teacherId && (s.startTime.compareTo(from) < 0 || s.endTime.compareTo(to) > 0)) s.label,
    ];
    if (outside.isNotEmpty) {
      throw RepoException('These time slots would be outside the new working hours (${fmtRange(from, to)}): '
          '${outside.join('; ')}. Remove or change them in Instructor Schedules first.');
    }
  }

  Future<List<T>> _sorted<T>(
    Map<int, Map<String, Object?>> Function(_Snapshot) table,
    T Function(Map<String, Object?>) make,
    List<String> order,
  ) async {
    final rows = table(await _data()).values.toList()
      ..sort((a, b) {
        for (final c in order) {
          final x = _compareText(a[c], b[c]);
          if (x != 0) return x;
        }
        return 0;
      });
    return rows.map(make).toList();
  }

  Future<List<Subject>> subjects() => _sorted((d) => d.subjects, Subject.fromMap, ['code']);
  Future<List<Teacher>> teachers() => _sorted((d) => d.teachers, Teacher.fromMap, ['name']);
  Future<List<Room>> rooms() => _sorted((d) => d.rooms, Room.fromMap, ['room_number']);
  Future<List<Section>> sections() => _sorted((d) => d.sections, Section.fromMap, ['program', 'year_level', 'name']);
  Future<List<Student>> students() => _sorted((d) => d.students, Student.fromMap, ['name']);

  // ---------------------------------------------------------------------------
  // Schedules
  // ---------------------------------------------------------------------------

  Future<List<ScheduleEntry>> allSchedules() async => List.of((await _data()).schedules);

  /// Search + filter, with each row's conflict types attached.
  Future<List<ScheduleEntry>> searchSchedules(ScheduleFilter f) async {
    final all = await allSchedules();
    final report = findAllConflicts(all);
    final q = f.query.trim().toLowerCase();
    return [
      for (final s in all)
        if ((f.teacherId == null || s.teacherId == f.teacherId) &&
            (f.roomId == null || s.roomId == f.roomId) &&
            (f.subjectId == null || s.subjectId == f.subjectId) &&
            (f.sectionId == null || s.sectionId == f.sectionId) &&
            (f.day == null || s.day == f.day) &&
            (q.isEmpty ||
                [s.subjectCode, s.subjectName, s.teacherName, s.roomNumber, s.sectionLabel, s.day]
                    .any((v) => v.toLowerCase().contains(q))))
          s.withConflicts(_ordered(report.typesById[s.id])),
    ];
  }

  List<ConflictType> _ordered(Set<ConflictType>? types) =>
      types == null ? const [] : ConflictType.values.where(types.contains).toList();

  /// Validates that [sectionId] can take the teacher slots [slotIds] (editing class [id] when set)
  /// and returns the conflicts it would cause. Day, time, subject, teacher and room all come
  /// from the slots, so only the section can clash; slots are refused if another section has them.
  List<ConflictHit> _classConflicts(_Snapshot d, List<int> slotIds, int sectionId, int? id) {
    if (slotIds.isEmpty) throw RepoException('Choose at least one of the instructor\'s available time slots.');
    if (id != null && slotIds.length != 1) throw RepoException('Choose one time slot for this class.');
    final section = d.sections[sectionId];
    if (section == null) throw RepoException('Selected section no longer exists.');
    final slotById = {for (final s in d.slots) s.id: s};
    final hits = <ConflictHit>[];
    final accepted = <ScheduleEntry>[];
    for (final slotId in slotIds.toSet()) {
      final slot = slotById[slotId];
      if (slot == null) throw RepoException('That time slot no longer exists.');
      if (slot.isTaken && slot.scheduleId != id) {
        throw RepoException('${slot.label} is already taken by ${slot.sectionLabel}.');
      }
      final input = ScheduleInput(
        subjectId: slot.subjectId,
        teacherId: slot.teacherId,
        roomId: slot.roomId ?? 0,
        sectionId: sectionId,
        day: slot.day,
        startTime: slot.startTime,
        endTime: slot.endTime,
      );
      hits.addAll(findConflictsFor(input, [...d.schedules, ...accepted], excludeId: id));
      final room = d.rooms[slot.roomId];
      accepted.add(ScheduleEntry(
        id: -slotId, // not saved yet
        slotId: slotId,
        day: slot.day,
        startTime: slot.startTime,
        endTime: slot.endTime,
        subjectId: slot.subjectId,
        subjectCode: slot.subjectCode,
        subjectName: slot.subjectName,
        teacherId: slot.teacherId,
        teacherName: slot.teacherName,
        roomId: slot.roomId ?? 0,
        roomNumber: slot.roomNumber,
        roomCapacity: _id(room?['capacity']),
        sectionId: sectionId,
        yearLevel: '${section['year_level']}',
        sectionLabel: sectionLabelOf(section['program'], section['year_level'], section['name']),
      ));
    }
    return hits;
  }

  /// Conflicts [sectionId] would have if it took the teacher slots [slotIds].
  Future<List<ConflictHit>> checkConflicts({required List<int> slotIds, required int sectionId, int? excludeId}) async =>
      _classConflicts(await _data(), slotIds, sectionId, excludeId);

  /// Gives [sectionId] the teacher slots [slotIds], one class per slot ([id] == null), or moves
  /// class [id] to another slot / section. Throws [ScheduleConflictException] when it conflicts,
  /// unless [force] is true. Returns the conflicts it was saved with.
  Future<List<ConflictHit>> saveSchedule({
    required List<int> slotIds,
    required int sectionId,
    int? id,
    bool force = false,
  }) async {
    final d = await _data(fresh: true); // check against the latest data, not a cached copy
    final conflicts = _classConflicts(d, slotIds, sectionId, id);
    if (conflicts.isNotEmpty && !force) throw ScheduleConflictException(conflicts);
    await _write(() async {
      if (id == null) {
        await backend.insert('schedules', [
          for (final slotId in slotIds.toSet()) {'slot_id': slotId, 'section_id': sectionId},
        ]);
      } else if (!await backend.update('schedules', id, {
        'slot_id': slotIds.single,
        'section_id': sectionId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      })) {
        throw RepoException('Schedule not found.');
      }
    }, duplicate: 'Another section just took that time slot. Choose another one.');
    _changed();
    return conflicts;
  }

  // ---------------------------------------------------------------------------
  // Teachers' fixed schedules (slots)
  // ---------------------------------------------------------------------------

  /// The instructors' fixed slots, each with the section that took it (if any).
  Future<List<TeacherSlot>> teacherSlots({int? teacherId}) async =>
      [for (final s in (await _data()).slots) if (teacherId == null || s.teacherId == teacherId) s];

  /// Problems with a new or edited slot (missing fields, or teacher / room conflicts), empty if none.
  /// Editing slot [id] changes that one slot, so [SlotInput.days] must hold one day.
  List<String> _slotProblems(_Snapshot d, SlotInput s, int? id) {
    final teacher = d.teachers[s.teacherId];
    final errors = <String>[
      if (teacher == null) 'Instructor is required.',
      if (teacher != null && teacher['room_id'] == null)
        '${teacher['name']} has no fixed room yet. Set one on the Instructors page first.',
      if (!d.subjects.containsKey(s.subjectId)) 'Subject is required.',
      if (s.days.isEmpty || s.days.any((day) => !kDays.contains(day))) 'Choose at least one day.',
      if (id != null && s.days.length > 1) 'Choose one day when editing a slot.',
      if (!kTimePattern.hasMatch(s.startTime)) 'Start time is required.',
      if (!kTimePattern.hasMatch(s.endTime)) 'End time is required.',
      if (kTimePattern.hasMatch(s.startTime) &&
          kTimePattern.hasMatch(s.endTime) &&
          s.startTime.compareTo(s.endTime) >= 0)
        'End time must be later than start time.',
    ];
    if (errors.isNotEmpty || teacher == null) return errors;
    final t = Teacher.fromMap(teacher);
    if (s.startTime.compareTo(t.hoursFrom) < 0 || s.endTime.compareTo(t.hoursTo) > 0) {
      return ['${fmtRange(s.startTime, s.endTime)} is outside ${t.name}\'s working hours (${t.hoursLabel}).'];
    }
    return [
      for (final day in s.days)
        ...findSlotConflicts(
          teacherId: s.teacherId,
          teacherName: '${teacher['name']}',
          roomId: _id(teacher['room_id']),
          day: day,
          startTime: s.startTime,
          endTime: s.endTime,
          existing: d.slots,
          excludeId: id,
        ),
    ];
  }

  /// Validation and teacher / room conflict messages for a slot being filled in.
  Future<List<String>> checkSlot(SlotInput input, {int? id}) async => _slotProblems(await _data(), input, id);

  /// Adds one slot per day in [input] to the instructor's fixed schedule, or changes slot [id].
  /// Teacher and room conflicts are refused: a instructor's fixed schedule must be workable.
  Future<void> saveSlots(SlotInput input, {int? id}) async {
    final d = await _data(fresh: true);
    final problems = _slotProblems(d, input, id);
    if (problems.isNotEmpty) throw RepoException(problems.join(' '));
    Map<String, Object?> row(String day) => {
          'teacher_id': input.teacherId,
          'subject_id': input.subjectId,
          'day': day,
          'start_time': input.startTime,
          'end_time': input.endTime,
        };
    await _write(() async {
      if (id == null) {
        await backend.insert('teacher_slots', [for (final day in input.days) row(day)]);
      } else if (!await backend.update('teacher_slots', id, row(input.days.single))) {
        throw RepoException('Time slot not found.');
      }
    }, duplicate: 'The instructor already has a slot starting at that time.');
    _changed();
  }

  /// Removes a slot from a instructor's schedule. A slot a section has taken must be freed first.
  Future<void> deleteSlot(int id) async {
    final d = await _data(fresh: true);
    final slot = d.slots.where((s) => s.id == id).firstOrNull;
    if (slot == null) throw RepoException('Time slot not found.');
    if (slot.isTaken) {
      throw RepoException('${slot.label} is taken by ${slot.sectionLabel}. '
          'Remove that class on the Schedules page first.');
    }
    await _write(() => backend.delete('teacher_slots', {'id': id}));
    _changed();
  }

  Future<void> deleteSchedule(int id) async {
    await _write(() => backend.delete('schedules', {'id': id}));
    _changed();
  }

  Future<ConflictReport> conflicts() async => findAllConflicts(await allSchedules());

  Future<Stats> stats() async {
    final d = await _data();
    return Stats(
      subjects: d.subjects.length,
      teachers: d.teachers.length,
      rooms: d.rooms.length,
      sections: d.sections.length,
      students: d.students.length,
      schedules: d.schedules.length,
      conflicts: findAllConflicts(d.schedules),
    );
  }

  // ---------------------------------------------------------------------------
  // Student schedule picking
  // ---------------------------------------------------------------------------

  List<ClassOffering> _classes(_Snapshot d) {
    final counts = <String, int>{};
    for (final e in d.tables['enrollments']!) {
      final key = classKey(_id(e['subject_id']), _id(e['teacher_id']), _id(e['section_id']));
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return groupClasses(d.schedules, counts, units: {for (final s in d.subjects.values) _id(s['id']): Subject.fromMap(s).units});
  }

  List<PickedClass> _picks(_Snapshot d, int studentId, List<ClassOffering> classes) {
    final byKey = {for (final c in classes) c.key: c};
    final picks = <PickedClass>[];
    for (final e in d.tables['enrollments']!) {
      if (_id(e['student_id']) != studentId) continue;
      final (subjectId, teacherId, sectionId) = (_id(e['subject_id']), _id(e['teacher_id']), _id(e['section_id']));
      final sub = d.subjects[subjectId], t = d.teachers[teacherId], sec = d.sections[sectionId];
      if (sub == null || t == null || sec == null) continue;
      picks.add(PickedClass(
        enrollmentId: _id(e['id']),
        subjectId: subjectId,
        subjectCode: '${sub['code']}',
        subjectName: '${sub['name']}',
        teacherId: teacherId,
        teacherName: '${t['name']}',
        sectionId: sectionId,
        sectionLabel: sectionLabelOf(sec['program'], sec['year_level'], sec['name']),
        meetings: byKey[classKey(subjectId, teacherId, sectionId)]?.meetings ?? const [],
        units: Subject.fromMap(sub).units,
      ));
    }
    return picks..sort((a, b) => a.subjectCode.compareTo(b.subjectCode));
  }

  Student _student(_Snapshot d, int id) {
    final row = d.students[id];
    if (row == null) throw RepoException('Student not found.');
    return Student.fromMap(row);
  }

  /// Teachers' classes, evaluated for [studentId] (can it be picked, and if not, why).
  Future<List<ClassOffering>> offerings({
    int? studentId,
    int? teacherId,
    int? subjectId,
    String? yearLevel,
    String query = '',
  }) async {
    final d = await _data();
    final classes = _classes(d);
    final picks = studentId == null ? null : _picks(d, studentId, classes);
    final q = query.trim().toLowerCase();
    final result = classes.where((c) {
      if (teacherId != null && c.teacherId != teacherId) return false;
      if (subjectId != null && c.subjectId != subjectId) return false;
      if (yearLevel != null && c.yearLevel.toLowerCase() != yearLevel.toLowerCase()) return false;
      if (q.isNotEmpty &&
          ![
            c.subjectCode, c.subjectName, c.teacherName, c.sectionLabel,
            for (final m in c.meetings) ...[m.day, m.roomNumber],
          ].any((v) => v.toLowerCase().contains(q))) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final t = a.teacherName.compareTo(b.teacherName);
        if (t != 0) return t;
        final s = a.subjectCode.compareTo(b.subjectCode);
        return s != 0 ? s : a.sectionLabel.compareTo(b.sectionLabel);
      });
    if (picks != null) {
      for (final c in result) {
        evaluateOffering(c, picks);
      }
    }
    return result;
  }

  Future<StudentSchedule> studentSchedule(int studentId) async {
    final d = await _data();
    final student = _student(d, studentId);
    final picks = _picks(d, studentId, _classes(d));
    final clash = overlappingMeetingIds(picks);
    final meetings = [
      for (final p in picks)
        for (final m in p.meetings) m.withConflicts(clash.contains(m.id) ? const [ConflictType.student] : const []),
    ]..sort(ScheduleEntry.compare);
    return StudentSchedule(student: student, classes: picks, meetings: meetings);
  }

  /// Picks a instructor's class for a student, enforcing the picking rules.
  Future<void> pickClass(int studentId, ClassOffering offering) async {
    final d = await _data(fresh: true);
    _student(d, studentId);
    final classes = _classes(d);
    final current = classes.where((c) => c.key == offering.key).firstOrNull;
    if (current == null) throw RepoException('That class is no longer offered.');
    evaluateOffering(current, _picks(d, studentId, classes));
    switch (current.status) {
      case PickStatus.picked:
        throw RepoException('Already picked this class.');
      case PickStatus.blocked:
      case PickStatus.full:
        throw RepoException(current.reason);
      case PickStatus.available:
        await _write(
          () => backend.insert('enrollments', [
            {
              'student_id': studentId,
              'subject_id': current.subjectId,
              'teacher_id': current.teacherId,
              'section_id': current.sectionId,
            },
          ]),
          duplicate: 'This student already picked a class for ${current.subjectCode}.',
        );
        _changed();
    }
  }

  Future<void> dropClass(int studentId, int enrollmentId) async {
    await _write(() => backend.delete('enrollments', {'id': enrollmentId, 'student_id': studentId}));
    _changed();
  }

  // ---------------------------------------------------------------------------
  // Settings + sample data
  // ---------------------------------------------------------------------------

  Future<String> setting(String key) async => (await _data()).settings[key] ?? '';

  Future<void> setSetting(String key, String value) async {
    await _write(() => backend.upsert('settings', {'key': key, 'value': value}, keyColumn: 'key'));
    _cache = null; // no reload needed on screen; the next read picks it up
  }

  /// Loads the starter data (subjects, rooms, sections; [withPeople] adds sample instructors and
  /// students) when every table is empty. Returns true if it did.
  Future<bool> seedIfEmpty({bool withPeople = false}) async {
    final d = await _data(fresh: true);
    if (kDataTables.any((t) => d.tables[t]!.isNotEmpty)) return false;
    await _write(() => insertSampleData(backend, withPeople: withPeople));
    _changed();
    return true;
  }

  /// Wipes all records; reloads the starter data unless [empty].
  Future<void> resetData({bool empty = false, bool withPeople = false}) async {
    try {
      await _write(() async {
        await clearAllData(backend);
        if (!empty) await insertSampleData(backend, withPeople: withPeople);
      });
    } finally {
      _changed(); // show whatever is there now, even after a failure part-way
    }
  }
}

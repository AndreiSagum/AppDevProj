import 'package:class_scheduling/data/backend.dart';
import 'package:class_scheduling/data/entities.dart';
import 'package:class_scheduling/data/models.dart';
import 'package:class_scheduling/data/repository.dart';
import 'package:class_scheduling/logic/enrollment.dart';
import 'package:class_scheduling/utils/time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Repository repo;

  setUp(() async {
    repo = Repository(MemoryBackend());
    await repo.seedIfEmpty(withPeople: true);
  });

  Future<int> idOf(EntityKind kind, String column, String value) async =>
      (await repo.listRecords(kind)).firstWhere((r) => r[column] == value)['id'] as int;

  Matcher repoError(String text) => throwsA(isA<RepoException>().having((e) => e.message, 'message', contains(text)));

  Future<TeacherSlot> slot(String teacher, String day, String start) async =>
      (await repo.teacherSlots()).firstWhere((s) => s.teacherName == teacher && s.day == day && s.startTime == start);

  Future<int> sectionId(String label) async => (await repo.sections()).firstWhere((s) => s.label == label).id;

  test('BSIT sample data: block sections, fixed rooms and slots; one section conflict', () async {
    final stats = await repo.stats();
    expect(stats.schedules, 54);
    expect(stats.subjects, 18);
    expect(stats.rooms, 9);
    expect(stats.students, 6);
    expect(stats.conflicts.total, 1);
    expect(stats.conflicts.count(ConflictType.section), 1);
    expect((await repo.sections()).map((s) => s.label),
        ['BSIT 1-A', 'BSIT 1-B', 'BSIT 2-A', 'BSIT 2-B', 'BSIT 3-A', 'BSIT 4-A']);
    expect((await repo.teachers()).every((t) => t.roomId != null), isTrue);
    final slots = await repo.teacherSlots();
    expect(slots, hasLength(70));
    expect(slots.where((s) => !s.isTaken), hasLength(16));
    // Every slot is a college period: a 1.5-hour lecture or a 3-hour laboratory.
    expect(slots.every((s) => kPeriods.contains((s.startTime, s.endTime))), isTrue);
    // Every class meets in its instructor's fixed room.
    final rooms = {for (final t in await repo.teachers()) t.id: t.roomId};
    expect((await repo.allSchedules()).every((s) => s.roomId == rooms[s.teacherId]), isTrue);
    expect(await repo.seedIfEmpty(), isFalse);
  });

  test('college periods and day patterns', () {
    expect(dayPattern(['Wednesday', 'Monday']), 'MW');
    expect(dayPattern(['Tuesday', 'Thursday']), 'TTh');
    expect(periodsWithin('10:30', '16:30', kLabBlocks), [('10:30', '13:30'), ('13:30', '16:30')]);
    expect(sectionLabelOf('BSIT', '3rd Year', 'B'), 'BSIT 3-B');
  });

  test('a section takes an instructor\'s open slot; day, time and room come from the slot', () async {
    await repo.saveRecord(EntityKind.sections, null, {'program': 'BSIT', 'year_level': '1st Year', 'name': 'C'});
    final c = await sectionId('BSIT 1-C');
    final open = await slot('Ricardo Dela Cruz', 'Monday', '09:00');
    expect(open.isTaken, isFalse);

    expect(await repo.saveSchedule(slotIds: [open.id], sectionId: c), isEmpty);
    final added = (await repo.allSchedules()).firstWhere((s) => s.slotId == open.id);
    expect([added.day, added.startTime, added.endTime, added.roomNumber, added.subjectCode, added.sectionLabel],
        ['Monday', '09:00', '10:30', 'CL 1', 'CC 102', 'BSIT 1-C']);

    // The slot is no longer available to other sections.
    expect((await slot('Ricardo Dela Cruz', 'Monday', '09:00')).sectionLabel, 'BSIT 1-C');
    await expectLater(repo.saveSchedule(slotIds: [open.id], sectionId: await sectionId('BSIT 1-B')),
        repoError('already taken'));
  });

  test('section conflicts need "Save anyway"', () async {
    final a = await sectionId('BSIT 1-A');
    final pe = await slot('Lea Ramirez', 'Saturday', '09:00'); // 1-A has NSTP 1 until 10:30
    final hits = await repo.checkConflicts(slotIds: [pe.id], sectionId: a);
    expect(hits.map((h) => h.types), everyElement([ConflictType.section]));
    await expectLater(repo.saveSchedule(slotIds: [pe.id], sectionId: a), throwsA(isA<ScheduleConflictException>()));
    expect(await repo.saveSchedule(slotIds: [pe.id], sectionId: a, force: true), isNotEmpty);
    expect((await repo.stats()).schedules, 55);
  });

  test('editing a class does not clash with itself', () async {
    final s = (await repo.allSchedules()).first;
    expect(await repo.checkConflicts(slotIds: [s.slotId], sectionId: s.sectionId, excludeId: s.id), isEmpty);
    await repo.saveSchedule(slotIds: [s.slotId], sectionId: s.sectionId, id: s.id);
  });

  test('instructor slots refuse instructor and room conflicts', () async {
    final ricardo = await idOf(EntityKind.teachers, 'name', 'Ricardo Dela Cruz');
    final angela = await idOf(EntityKind.teachers, 'name', 'Angela Bautista');
    final cc102 = await idOf(EntityKind.subjects, 'code', 'CC 102');
    final cl1 = await idOf(EntityKind.rooms, 'room_number', 'CL 1');

    // Ricardo already teaches Monday 7:30-9:00, so a Monday morning lab clashes.
    SlotInput at(int teacher, List<String> days, String start, String end) =>
        SlotInput(teacherId: teacher, subjectId: cc102, days: days, startTime: start, endTime: end);
    await expectLater(repo.saveSlots(at(ricardo, ['Monday'], '07:30', '10:30')), repoError('Instructor conflict'));

    // Another instructor can't move into CL 1 while Ricardo's slots are there...
    await expectLater(
      repo.saveRecord(EntityKind.teachers, angela, {'name': 'Angela Bautista', 'room_id': '$cl1'}),
      repoError('not free'),
    );
    // ...and a new instructor sharing CL 1 can't take a slot at the same time.
    await repo.saveRecord(EntityKind.teachers, null, {'name': 'New Instructor', 'room_id': '$cl1'});
    final newcomer = await idOf(EntityKind.teachers, 'name', 'New Instructor');
    await expectLater(repo.saveSlots(at(newcomer, ['Monday'], '07:30', '09:00')), repoError('Room conflict'));

    // Free times are fine; one slot per chosen day (MW).
    await repo.saveSlots(at(newcomer, kDayPatterns['MW']!, '15:00', '16:30'));
    expect((await repo.teacherSlots(teacherId: newcomer)).map((s) => s.day), ['Monday', 'Wednesday']);

    // A taken slot can't be removed; an open one can.
    await expectLater(repo.deleteSlot((await slot('Ricardo Dela Cruz', 'Monday', '07:30')).id), repoError('taken by'));
    await repo.deleteSlot((await slot('Ricardo Dela Cruz', 'Monday', '09:00')).id);
  });

  test('slots must fall inside the instructor\'s fixed working hours', () async {
    final ricardo = await idOf(EntityKind.teachers, 'name', 'Ricardo Dela Cruz');
    final cc102 = await idOf(EntityKind.subjects, 'code', 'CC 102');
    final cl1 = await idOf(EntityKind.rooms, 'room_number', 'CL 1');
    expect((await repo.teachers()).firstWhere((t) => t.id == ricardo).hoursLabel, '7:30 AM – 4:30 PM');

    SlotInput evening() =>
        SlotInput(teacherId: ricardo, subjectId: cc102, days: ['Monday'], startTime: '16:30', endTime: '18:00');
    // Ricardo works 7:30 AM - 4:30 PM, so a 4:30 PM class is refused.
    await expectLater(repo.saveSlots(evening()), repoError('outside Ricardo Dela Cruz\'s working hours'));
    // His hours can't shrink past his existing slots (he has labs until 1:30 PM)...
    Map<String, Object?> hours(String from, String to) =>
        {'name': 'Ricardo Dela Cruz', 'room_id': '$cl1', 'start_time': from, 'end_time': to};
    await expectLater(repo.saveRecord(EntityKind.teachers, ricardo, hours('07:30', '12:00')), repoError('outside the new'));
    await expectLater(repo.saveRecord(EntityKind.teachers, ricardo, hours('16:30', '07:30')), repoError('later than'));
    // ...but can grow, and then the evening period is allowed.
    await repo.saveRecord(EntityKind.teachers, ricardo, hours('07:30', '19:30'));
    await repo.saveSlots(evening());
  });

  test('validation and referential rules', () async {
    await expectLater(
      repo.saveRecord(EntityKind.subjects, null, {'code': 'cc 101', 'name': 'Duplicate'}),
      repoError('already exists'),
    );
    await expectLater(repo.saveRecord(EntityKind.teachers, null, {'name': '  '}), repoError('required'));
    await expectLater(repo.saveRecord(EntityKind.teachers, null, {'name': 'No Room'}), repoError('Fixed Room is required'));
    // Department is one of the colleges (CICS, CAS, COA); new instructors default to CICS.
    final cl1 = await idOf(EntityKind.rooms, 'room_number', 'CL 1');
    await expectLater(
      repo.saveRecord(EntityKind.teachers, null, {'name': 'X', 'room_id': '$cl1', 'department': 'Nursing'}),
      repoError('Department must be one of: CICS, CAS, COA'),
    );
    await repo.saveRecord(EntityKind.teachers, null, {'name': 'Accountancy Instructor', 'room_id': '$cl1', 'department': 'coa'});
    await repo.saveRecord(EntityKind.teachers, null, {'name': 'Default Instructor', 'room_id': '$cl1'});
    final depts = {for (final t in await repo.teachers()) t.name: t.department};
    expect([depts['Accountancy Instructor'], depts['Default Instructor']], ['COA', 'CICS']);
    await expectLater(
      repo.saveRecord(EntityKind.sections, null, {'program': 'bsit', 'year_level': '1st Year', 'name': 'a'}),
      repoError('already exists'),
    );
    await expectLater(
      repo.deleteRecord(EntityKind.teachers, await idOf(EntityKind.teachers, 'name', 'Ricardo Dela Cruz')),
      repoError('used by'),
    );
    await expectLater(
      repo.deleteRecord(EntityKind.rooms, await idOf(EntityKind.rooms, 'room_number', 'CL 1')),
      repoError('fixed room'),
    );
    await expectLater(
      repo.deleteRecord(EntityKind.subjects, await idOf(EntityKind.subjects, 'code', 'CC 101')),
      repoError('slot'),
    );
    await expectLater(repo.saveSchedule(slotIds: [], sectionId: 1), throwsA(isA<RepoException>()));
  });

  test('search and filter schedules', () async {
    final saturday = await repo.searchSchedules(const ScheduleFilter(query: 'bsit 1-a', day: 'Saturday'));
    expect(saturday, hasLength(2));
    expect(saturday.every((s) => s.conflicts.contains(ConflictType.section)), isTrue);
    final teacherId = await idOf(EntityKind.teachers, 'name', 'Kristine Villareal');
    final byTeacher = await repo.searchSchedules(ScheduleFilter(teacherId: teacherId));
    expect(byTeacher.every((s) => s.teacherName == 'Kristine Villareal' && s.roomNumber == 'CL 4'), isTrue);
  });

  test('students enlist in instructors’ classes with the rules enforced', () async {
    final andrea = await idOf(EntityKind.students, 'name', 'Andrea Lim');
    final schedule = await repo.studentSchedule(andrea);
    expect(schedule.classes.map((c) => c.subjectCode), ['CC 101', 'CC 102', 'GE 4']);
    expect(schedule.units, 9);
    expect(schedule.overlaps, 0);
    // A lab subject meets once for lecture and once for laboratory.
    expect(meetingSummary(schedule.classes.first.meetings),
        ['M · 7:30 AM – 9:00 AM · Room CL 2', 'F · 7:30 AM – 10:30 AM · Room CL 2']);

    final offers = await repo.offerings(studentId: andrea, yearLevel: '1st Year');
    expect(offers.every((o) => o.sectionLabel.startsWith('BSIT 1-')), isTrue);
    ClassOffering find(String code, String section) =>
        offers.firstWhere((o) => o.subjectCode == code && o.sectionLabel == section);

    expect(find('CC 101', 'BSIT 1-A').status, PickStatus.picked);
    expect(find('CC 102', 'BSIT 1-B').status, PickStatus.blocked); // same subject
    expect(find('GE 5', 'BSIT 1-B').reason, contains('Time conflict with GE 4 (MW'));
    final ge5 = find('GE 5', 'BSIT 1-A');
    expect(ge5.status, PickStatus.available);
    expect(ge5.units, 3);

    await repo.pickClass(andrea, ge5);
    await expectLater(repo.pickClass(andrea, find('GE 5', 'BSIT 1-B')), throwsA(isA<RepoException>()));
    final after = await repo.studentSchedule(andrea);
    expect(after.classes, hasLength(4));
    expect(after.units, 12);

    await repo.dropClass(andrea, after.classes.first.enrollmentId);
    expect((await repo.studentSchedule(andrea)).classes, hasLength(3));

    await repo.deleteRecord(EntityKind.students, andrea); // removes picks too
    expect((await repo.stats()).students, 5);
  });

  test('a student can carry at most $kMaxUnitLoad units', () async {
    final meeting = (await repo.allSchedules()).firstWhere((s) => s.subjectCode == 'IT 413');
    final offer = ClassOffering(
      subjectId: meeting.subjectId,
      subjectCode: meeting.subjectCode,
      subjectName: meeting.subjectName,
      teacherId: meeting.teacherId,
      teacherName: meeting.teacherName,
      sectionId: meeting.sectionId,
      sectionLabel: meeting.sectionLabel,
      yearLevel: meeting.yearLevel,
      units: 3,
    )..capacity = 40;
    offer.meetings.add(meeting);
    PickedClass picked(int units) => PickedClass(
          enrollmentId: 1,
          subjectId: -1,
          subjectCode: 'OTHER',
          subjectName: 'Other subjects',
          teacherId: -1,
          teacherName: '',
          sectionId: -1,
          sectionLabel: '',
          meetings: const [],
          units: units,
        );

    evaluateOffering(offer, [picked(23)]);
    expect(offer.status, PickStatus.available); // 23 + 3 = 26
    evaluateOffering(offer, [picked(24)]);
    expect(offer.status, PickStatus.blocked);
    expect(offer.reason, contains('$kMaxUnitLoad-unit load'));
  });

  test('the starter data has no people: instructors and students are entered by the user', () async {
    await repo.resetData();
    final stats = await repo.stats();
    expect([stats.subjects, stats.rooms, stats.sections], [18, 9, 6]);
    expect([stats.teachers, stats.students, stats.schedules], everyElement(0));
    expect(await repo.teacherSlots(), isEmpty);

    // The user adds an instructor and a student, then builds a class from scratch.
    final cl1 = await idOf(EntityKind.rooms, 'room_number', 'CL 1');
    await repo.saveRecord(EntityKind.teachers, null,
        {'name': 'My Instructor', 'room_id': '$cl1', 'start_time': '07:30', 'end_time': '16:30'});
    final teacher = await idOf(EntityKind.teachers, 'name', 'My Instructor');
    await repo.saveSlots(SlotInput(
      teacherId: teacher,
      subjectId: await idOf(EntityKind.subjects, 'code', 'CC 102'),
      days: kDayPatterns['TTh']!,
      startTime: '09:00',
      endTime: '10:30',
    ));
    final slots = await repo.teacherSlots(teacherId: teacher);
    await repo.saveSchedule(slotIds: [for (final s in slots) s.id], sectionId: await sectionId('BSIT 1-A'));
    await repo.saveRecord(EntityKind.students, null,
        {'student_no': '2026-00001', 'name': 'My Student', 'program': 'BSIT', 'year_level': '1st Year'});
    final student = await idOf(EntityKind.students, 'name', 'My Student');
    final offer = (await repo.offerings(studentId: student, yearLevel: '1st Year')).single;
    expect(meetingSummary(offer.meetings), ['TTh · 9:00 AM – 10:30 AM · Room CL 1']);
    await repo.pickClass(student, offer);
    expect((await repo.studentSchedule(student)).units, 3);
  });

  test('reset to empty clears every table', () async {
    await repo.resetData(empty: true);
    final stats = await repo.stats();
    expect([stats.subjects, stats.teachers, stats.rooms, stats.sections, stats.students, stats.schedules],
        everyElement(0));
    expect(await repo.teacherSlots(), isEmpty);
  });
}

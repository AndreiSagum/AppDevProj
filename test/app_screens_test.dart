import 'package:class_scheduling/app.dart';
import 'package:class_scheduling/data/backend.dart';
import 'package:class_scheduling/data/repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens every screen (and the add forms) on a desktop-sized window and checks nothing throws.
void main() {
  late Repository repo;

  setUp(() async {
    repo = Repository(MemoryBackend());
    await repo.seedIfEmpty(withPeople: true);
  });


  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('every screen renders before any instructors or students are entered', (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final starter = Repository(MemoryBackend());
    await tester.runAsync(starter.seedIfEmpty);

    await tester.pumpWidget(SchedulingApp(repo: starter));
    await settle(tester);
    Nav nav() => AppScope.of(tester.element(find.byType(Scaffold).first)).nav;
    for (final page in AppPage.values) {
      nav().go(page);
      await settle(tester);
      final error = tester.takeException();
      expect(error, isNull, reason: '${page.name}: ${error is FlutterError ? error.toStringDeep() : error}');
    }
    nav().go(AppPage.teacherSlots);
    await settle(tester);
    expect(find.textContaining('Add an instructor on the Instructors page first'), findsOneWidget);
  });

  testWidgets('every screen renders', (tester) async {
    tester.view.physicalSize = const Size(1500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      debugPrint(details.toString()); // full diagnostics (which widget) in the test log
      original?.call(details);
    };
    addTearDown(() => FlutterError.onError = original);

    await tester.pumpWidget(SchedulingApp(repo: repo));
    await settle(tester);
    expect(find.text('Dashboard'), findsWidgets);
    expect(find.textContaining('Section conflict'), findsWidgets);

    // AppScope sits inside SchedulingApp, so look it up from a descendant.
    Nav nav() => AppScope.of(tester.element(find.byType(Scaffold).first)).nav;

    final expected = {
      AppPage.teacherSlots: 'Instructor Schedules',
      AppPage.schedules: 'Class Schedules',
      AppPage.conflicts: 'Conflict Detection',
      AppPage.pick: 'Pick Schedule',
      AppPage.reports: 'Reports',
      AppPage.students: 'Students',
      AppPage.subjects: 'Subjects',
      AppPage.teachers: 'Instructors',
      AppPage.rooms: 'Rooms',
      AppPage.sections: 'Year Levels / Sections',
    };
    for (final MapEntry(key: page, value: title) in expected.entries) {
      nav().go(page);
      await settle(tester);
      expect(find.text(title), findsWidgets, reason: page.name);
      final error = tester.takeException();
      expect(error, isNull, reason: '${page.name}: ${error is FlutterError ? error.toStringDeep() : error}');
    }

    // Pick Schedule with a student selected shows the teachers' classes.
    final andrea = (await tester.runAsync(repo.students))!.firstWhere((s) => s.name == 'Andrea Lim');
    nav().go(AppPage.pick, {'student': andrea.id});
    await settle(tester);
    expect(find.text('Andrea Lim’s schedule'), findsOneWidget);
    expect(find.text('Full schedule'), findsWidgets);

    // Add-schedule form opens and shows the live conflict panel.
    nav().go(AppPage.schedules);
    await settle(tester);
    await tester.tap(find.text('Add Schedule'));
    await settle(tester);
    expect(find.text('Add Classes'), findsOneWidget);
    expect(find.textContaining('to check for conflicts'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    // Teacher Schedules: the add-slots form shows the teacher's fixed room.
    nav().go(AppPage.teacherSlots);
    await settle(tester);
    expect(find.textContaining('Fixed room: Room'), findsOneWidget);
    expect(find.text('AVAILABLE'), findsWidgets);
    await tester.tap(find.text('Add Time Slots'));
    await settle(tester);
    expect(find.textContaining('Add time slots'), findsOneWidget);
    expect(find.text('Room (instructor\'s fixed room)'), findsOneWidget);
    expect(find.text('Lecture (1.5 hrs)'), findsOneWidget);
    expect(find.text('Laboratory (3 hrs)'), findsOneWidget);
    expect(find.text('TTh'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    // Add-record forms open; teachers need a fixed room.
    nav().go(AppPage.rooms);
    await settle(tester);
    await tester.tap(find.text('Add Room'));
    await settle(tester);
    expect(find.text('Room Number *'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    nav().go(AppPage.teachers);
    await settle(tester);
    await tester.tap(find.text('Add Instructor'));
    await settle(tester);
    expect(find.text('Fixed Room *'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

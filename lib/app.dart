import 'package:flutter/material.dart';

import 'data/entities.dart';
import 'data/repository.dart';
import 'ui/common.dart';
import 'ui/conflicts_page.dart';
import 'ui/dashboard_page.dart';
import 'ui/pick_schedule_page.dart';
import 'ui/records_page.dart';
import 'ui/reports_page.dart';
import 'ui/schedules_page.dart';
import 'ui/teacher_schedule_page.dart';

enum AppPage {
  dashboard('Dashboard', Icons.dashboard_outlined),
  teacherSlots('Instructor Schedules', Icons.event_note_outlined),
  schedules('Schedules', Icons.calendar_month_outlined),
  conflicts('Conflicts', Icons.warning_amber_rounded),
  pick('Pick Schedule', Icons.how_to_reg_outlined),
  reports('Reports', Icons.print_outlined),
  students('Students', Icons.school_outlined),
  subjects('Subjects', Icons.menu_book_outlined),
  teachers('Instructors', Icons.person_outline),
  rooms('Rooms', Icons.meeting_room_outlined),
  sections('Year Levels / Sections', Icons.groups_outlined);

  const AppPage(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Which page is showing, plus optional arguments (e.g. a filter or a pre-selected student).
class Nav extends ChangeNotifier {
  AppPage page = AppPage.dashboard;
  Map<String, Object?> args = const {};
  int version = 0;

  void go(AppPage to, [Map<String, Object?> arguments = const {}]) {
    page = to;
    args = arguments;
    version++;
    notifyListeners();
  }
}

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.repo, required this.nav, required super.child});

  final Repository repo;
  final Nav nav;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope oldWidget) => false;
}

class SchedulingApp extends StatefulWidget {
  const SchedulingApp({super.key, required this.repo});
  final Repository repo;

  @override
  State<SchedulingApp> createState() => _SchedulingAppState();
}

class _SchedulingAppState extends State<SchedulingApp> {
  final nav = Nav();

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2F5BEA));
    return AppScope(
      repo: widget.repo,
      nav: nav,
      child: MaterialApp(
        title: 'Class Scheduling System',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: scheme,
          scaffoldBackgroundColor: const Color(0xFFF4F6FA),
          cardTheme: CardThemeData(
            color: Colors.white,
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: Color(0xFFE3E7EF)),
            ),
          ),
          inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
          ),
          dataTableTheme: const DataTableThemeData(
            headingRowColor: WidgetStatePropertyAll(Color(0xFFF8F9FC)),
            headingTextStyle: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF475467), fontSize: 12.5),
          ),
        ),
        home: const _Shell(),
      ),
    );
  }
}

class _Shell extends StatelessWidget {
  const _Shell();

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).nav;
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) {
        final page = Column(children: [
          const ConnectionBanner(),
          Expanded(child: KeyedSubtree(key: ValueKey(nav.version), child: _pageFor(nav.page, nav.args))),
        ]);
        return LayoutBuilder(builder: (context, c) {
          if (c.maxWidth >= 900) {
            // Sidebar is not const so it rebuilds on navigation and highlights the current page.
            return Scaffold(body: Row(children: [Sidebar(), Expanded(child: page)]));
          }
          return Scaffold(
            appBar: AppBar(title: Text(nav.page.label)),
            drawer: Drawer(width: 260, child: Sidebar(closeOnTap: true)),
            body: page,
          );
        });
      },
    );
  }

  Widget _pageFor(AppPage page, Map<String, Object?> args) => switch (page) {
        AppPage.dashboard => const DashboardPage(),
        AppPage.teacherSlots => TeacherSchedulePage(args: args),
        AppPage.schedules => SchedulesPage(args: args),
        AppPage.conflicts => const ConflictsPage(),
        AppPage.pick => PickSchedulePage(args: args),
        AppPage.reports => ReportsPage(args: args),
        AppPage.students => const RecordsPage(kind: EntityKind.students),
        AppPage.subjects => const RecordsPage(kind: EntityKind.subjects),
        AppPage.teachers => const RecordsPage(kind: EntityKind.teachers),
        AppPage.rooms => const RecordsPage(kind: EntityKind.rooms),
        AppPage.sections => const RecordsPage(kind: EntityKind.sections),
      };
}

class Sidebar extends StatefulWidget {
  const Sidebar({super.key, this.closeOnTap = false});
  final bool closeOnTap;

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> with RepoListener<Sidebar> {
  int conflicts = 0;

  @override
  Future<void> reload() async {
    final report = await repo.conflicts();
    if (mounted) setState(() => conflicts = report.total);
  }

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).nav;
    Widget item(AppPage p) {
      final selected = nav.page == p;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: Material(
          color: selected ? const Color(0xFF2F5BEA) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              if (widget.closeOnTap) Navigator.of(context).pop();
              nav.go(p);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Icon(p.icon, size: 19, color: selected ? Colors.white : const Color(0xFFC9D1E3)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(p.label,
                      style: TextStyle(color: selected ? Colors.white : const Color(0xFFC9D1E3), fontSize: 14)),
                ),
                if (p == AppPage.conflicts && conflicts > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: const Color(0xFFD92D20), borderRadius: BorderRadius.circular(99)),
                    child: Text('$conflicts',
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
              ]),
            ),
          ),
        ),
      );
    }

    Widget label(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 12, 6),
          child: Text(text.toUpperCase(),
              style: const TextStyle(color: Color(0xFF6C7894), fontSize: 11, letterSpacing: 1)),
        );

    return Container(
      width: 250,
      color: const Color(0xFF141B2D),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 16),
              child: Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFF2F5BEA), borderRadius: BorderRadius.circular(9)),
                  child: const Text('CS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Class Scheduling',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    Text('System', style: TextStyle(color: Color(0xFF8F9BB8), fontSize: 12)),
                  ]),
                ),
              ]),
            ),
            item(AppPage.dashboard),
            label('Scheduling'),
            item(AppPage.teacherSlots),
            item(AppPage.schedules),
            item(AppPage.conflicts),
            item(AppPage.pick),
            item(AppPage.reports),
            label('Records'),
            item(AppPage.students),
            item(AppPage.subjects),
            item(AppPage.teachers),
            item(AppPage.rooms),
            item(AppPage.sections),
          ],
        ),
      ),
    );
  }
}

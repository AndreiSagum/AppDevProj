import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../utils/time.dart';
import 'common.dart';
import 'schedule_form.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with RepoListener<DashboardPage> {
  Stats? stats;
  List<ScheduleEntry> today = [];

  /// Today's weekday name, or Monday on Sunday.
  final String day = DateTime.now().weekday <= kDays.length ? kDays[DateTime.now().weekday - 1] : kDays.first;

  @override
  Future<void> reload() async {
    final s = await repo.stats();
    final t = await repo.searchSchedules(ScheduleFilter(day: day));
    if (mounted) setState(() => (stats = s, today = t));
  }

  Future<void> _dataMenu(String action) async {
    switch (action) {
      case 'refresh':
        repo.refresh();
      case 'reset':
        if (await confirmDialog(context,
            title: 'Reload starter data',
            message: 'This deletes ALL current records (subjects, instructors, rooms, sections, students, '
                'schedules and picked classes) and loads the starter data again: the BSIT subjects, rooms '
                'and sections. Instructors and students are left for you to enter. This cannot be undone.',
            confirmText: 'Reload starter data')) {
          try {
            await repo.resetData();
            if (mounted) {
              showMessage(context, 'Starter data loaded. Add your instructors and students next.', success: true);
            }
          } on RepoException catch (e) {
            if (mounted) showMessage(context, e.message);
          }
        }
      case 'empty':
        if (await confirmDialog(context,
            title: 'Delete all data',
            message: 'This deletes ALL records and leaves the database empty. This cannot be undone.',
            confirmText: 'Delete everything')) {
          try {
            await repo.resetData(empty: true);
            if (mounted) showMessage(context, 'All data deleted.');
          } on RepoException catch (e) {
            if (mounted) showMessage(context, e.message);
          }
        }
      case 'about':
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Database'),
            content: SelectableText('All records are stored in:\n\n${repo.backend.description}\n\n'
                'Changes made on other devices appear here automatically; use Data -> Refresh to reload now.'),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final nav = AppScope.of(context).nav;
    if (s == null) return const Center(child: CircularProgressIndicator());
    final c = s.conflicts;

    return PageBody(
      title: 'Dashboard',
      subtitle: 'Overview of subjects, instructors, rooms, students and class schedules.',
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Data options',
          onSelected: _dataMenu,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'refresh', child: Text('Refresh')),
            PopupMenuItem(value: 'about', child: Text('Where is my data?')),
            PopupMenuItem(value: 'reset', child: Text('Reload starter data…')),
            PopupMenuItem(value: 'empty', child: Text('Delete all data…')),
          ],
          child: const Padding(
            padding: EdgeInsets.all(8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.storage_outlined), SizedBox(width: 6), Text('Data')]),
          ),
        ),
        FilledButton.icon(
          onPressed: () => showScheduleForm(context),
          icon: const Icon(Icons.add),
          label: const Text('Add Schedule'),
        ),
      ],
      children: [
        Wrap(spacing: 14, runSpacing: 14, children: [
          StatCard(label: 'Schedules', value: s.schedules, onTap: () => nav.go(AppPage.schedules)),
          StatCard(label: 'Subjects', value: s.subjects, onTap: () => nav.go(AppPage.subjects)),
          StatCard(label: 'Instructors', value: s.teachers, onTap: () => nav.go(AppPage.teachers)),
          StatCard(label: 'Rooms', value: s.rooms, onTap: () => nav.go(AppPage.rooms)),
          StatCard(label: 'Sections', value: s.sections, onTap: () => nav.go(AppPage.sections)),
          StatCard(label: 'Students', value: s.students, onTap: () => nav.go(AppPage.students)),
          StatCard(label: 'Conflicts', value: c.total, alert: c.total > 0, onTap: () => nav.go(AppPage.conflicts)),
        ]),
        const SizedBox(height: 18),
        LayoutBuilder(builder: (context, box) {
          final todayCard = SectionCard(
            title: "$day's classes",
            trailing: TextButton(
              onPressed: () => nav.go(AppPage.schedules, {'day': day}),
              child: const Text('View all'),
            ),
            child: today.isEmpty
                ? EmptyState('No classes scheduled on $day.')
                : Column(children: [
                    for (final r in today.take(10))
                      ListTile(
                        dense: true,
                        title: Text('${r.subjectCode} · ${r.sectionLabel}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${r.teacherName} · Room ${r.roomNumber}'),
                        trailing: Text(fmtRange(r.startTime, r.endTime)),
                      ),
                    if (today.length > 10)
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text('+ ${today.length - 10} more', style: const TextStyle(color: kMuted)),
                      ),
                  ]),
          );
          final conflictCard = SectionCard(
            title: 'Conflict summary',
            trailing: TextButton(onPressed: () => nav.go(AppPage.conflicts), child: const Text('Open conflicts')),
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 14, runSpacing: 8, children: [
                for (final t in [ConflictType.teacher, ConflictType.room, ConflictType.section])
                  Row(mainAxisSize: MainAxisSize.min, children: [Pill.conflict(t), Text('  ${c.count(t)}')]),
              ]),
              const SizedBox(height: 12),
              if (c.pairs.isEmpty)
                const Text('No conflicts. Every instructor, room and section is booked at most once per time slot.',
                    style: TextStyle(color: kMuted))
              else
                for (final m in c.pairs.take(5).expand((p) => p.messages))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('• $m', style: const TextStyle(fontSize: 13)),
                  ),
            ]),
          );
          if (box.maxWidth < 760) {
            return Column(children: [todayCard, const SizedBox(height: 16), conflictCard]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: todayCard),
            const SizedBox(width: 16),
            Expanded(child: conflictCard),
          ]);
        }),
      ],
    );
  }
}

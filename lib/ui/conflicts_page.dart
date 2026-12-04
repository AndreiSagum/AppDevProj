import 'package:flutter/material.dart';

import '../data/models.dart';
import '../utils/time.dart';
import 'common.dart';
import 'schedule_form.dart';

/// Conflict Detection: every pair of schedules that overlap and share an instructor, room or section.
class ConflictsPage extends StatefulWidget {
  const ConflictsPage({super.key});
  @override
  State<ConflictsPage> createState() => _ConflictsPageState();
}

class _ConflictsPageState extends State<ConflictsPage> with RepoListener<ConflictsPage> {
  ConflictReport? report;
  ConflictType? filter;

  @override
  Future<void> reload() async {
    final r = await repo.conflicts();
    if (mounted) setState(() => report = r);
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    if (r == null) return const Center(child: CircularProgressIndicator());
    final shown = filter == null ? r.pairs : r.pairs.where((p) => p.types.contains(filter)).toList();

    Widget mini(ScheduleEntry s) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FC),
            border: Border.all(color: kBorder),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s.subjectCode} · ${s.subjectName}', style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('${s.day}, ${fmtRange(s.startTime, s.endTime)}'),
                Text('${s.teacherName} · Room ${s.roomNumber} · ${s.sectionLabel}',
                    style: const TextStyle(color: kMuted, fontSize: 13)),
              ]),
            ),
            OutlinedButton(onPressed: () => showScheduleForm(context, existing: s), child: const Text('Edit')),
          ]),
        );

    return PageBody(
      title: 'Conflict Detection',
      subtitle: 'Schedules that overlap in time on the same day and share an instructor, room or section.',
      children: [
        Wrap(spacing: 14, runSpacing: 14, children: [
          StatCard(label: 'Total conflicts', value: r.total, alert: r.total > 0, onTap: () => setState(() => filter = null)),
          for (final t in [ConflictType.teacher, ConflictType.room, ConflictType.section])
            StatCard(
              label: '${t.label} conflicts',
              value: r.count(t),
              alert: r.count(t) > 0,
              onTap: () => setState(() => filter = t),
            ),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 8, children: [
          for (final t in <ConflictType?>[null, ConflictType.teacher, ConflictType.room, ConflictType.section])
            ChoiceChip(
              label: Text(t?.label ?? 'All'),
              selected: filter == t,
              onSelected: (_) => setState(() => filter = t),
            ),
        ]),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          Card(
            child: EmptyState(r.total == 0
                ? 'No conflicts found. Every instructor, room and section is booked at most once per time slot.'
                : 'No conflicts of this type.'),
          )
        else
          for (final p in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: const BoxDecoration(border: Border(left: BorderSide(color: kDanger, width: 4))),
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: conflictPills(p.types)),
                      Text('${p.a.day} · overlap ${fmtRange(p.overlapStart, p.overlapEnd)}',
                          style: const TextStyle(color: kMuted, fontSize: 13)),
                    ]),
                    const SizedBox(height: 8),
                    for (final m in p.messages)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $m', style: const TextStyle(color: Color(0xFF7A271A))),
                      ),
                    const SizedBox(height: 8),
                    LayoutBuilder(
                      builder: (context, c) => c.maxWidth < 640
                          ? Column(children: [mini(p.a), const SizedBox(height: 8), mini(p.b)])
                          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Expanded(child: mini(p.a)),
                              const SizedBox(width: 10),
                              Expanded(child: mini(p.b)),
                            ]),
                    ),
                  ]),
                ),
              ),
            ),
      ],
    );
  }
}

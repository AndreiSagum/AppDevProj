import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../data/entities.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../reports/report_data.dart';
import '../utils/time.dart';
import 'common.dart';

/// Add / edit / delete / view / search for one master-data record type.
class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, required this.kind});
  final EntityKind kind;

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> with RepoListener<RecordsPage> {
  final search = TextEditingController();
  final debounce = Debouncer();
  List<Map<String, Object?>>? rows;

  EntityKind get kind => widget.kind;

  @override
  Future<void> reload() async {
    final r = await repo.listRecords(kind, query: search.text);
    if (mounted) setState(() => rows = r);
  }

  @override
  void dispose() {
    search.dispose();
    debounce.dispose();
    super.dispose();
  }

  /// Which report type (if any) this record kind has.
  ReportType? get reportType => switch (kind) {
        EntityKind.teachers => ReportType.teacher,
        EntityKind.rooms => ReportType.room,
        EntityKind.sections => ReportType.section,
        EntityKind.students => ReportType.student,
        EntityKind.subjects => null,
      };

  void _openUsage(Map<String, Object?> row) {
    final nav = AppScope.of(context).nav;
    final id = row['id'] as int;
    if (kind == EntityKind.students) {
      nav.go(AppPage.pick, {'student': id});
    } else {
      nav.go(AppPage.schedules, {kind.scheduleColumn!: id});
    }
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final used = row['usage_count'] as int;
    final name = kind.nameOf(row);
    final extra = switch (kind) {
      EntityKind.students when used > 0 => ' Their $used picked class${used == 1 ? '' : 'es'} will also be removed.',
      EntityKind.teachers => ' Their free time slots will also be removed.',
      _ => '',
    };
    final ok = await confirmDialog(context,
        title: 'Delete ${kind.singular.toLowerCase()}',
        message: 'Delete ${kind.singular.toLowerCase()} “$name”?$extra This cannot be undone.');
    if (!ok) return;
    try {
      await repo.deleteRecord(kind, row['id'] as int);
      if (mounted) showMessage(context, '${kind.singular} deleted.', success: true);
    } on RepoException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    final nav = AppScope.of(context).nav;
    final columns = kind.fields.where((f) => f.showInTable).toList();
    final countLabel = kind == EntityKind.students ? 'Classes Picked' : 'Classes';

    return PageBody(
      title: kind.title,
      subtitle: kind.intro,
      actions: [
        FilledButton.icon(
          onPressed: () => showRecordForm(context, kind),
          icon: const Icon(Icons.add),
          label: Text('Add ${kind.singular}'),
        ),
      ],
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: search,
              decoration: InputDecoration(
                labelText: 'Search ${kind.title.toLowerCase()}',
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (_) => debounce(reload),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: list == null
              ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              : list.isEmpty
                  ? EmptyState(search.text.isEmpty
                      ? 'No ${kind.title.toLowerCase()} yet. Click “Add ${kind.singular}” to create one.'
                      : 'No matching records.')
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      WideTable(
                        columns: [
                          for (final f in columns) DataColumn(label: Text(f.label)),
                          DataColumn(label: Text(countLabel)),
                          const DataColumn(label: Text('')),
                        ],
                        rows: [
                          for (final r in list)
                            DataRow(cells: [
                              for (final f in columns)
                                DataCell(ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 280),
                                  child: Text(
                                    switch ('${r[f.kind == FieldKind.room ? '${f.key}_label' : f.key] ?? ''}') {
                                      '' => '—',
                                      final v when f.kind == FieldKind.room => 'Room $v',
                                      final v when f.kind == FieldKind.time && kTimePattern.hasMatch(v) => fmtTime(v),
                                      final v => v,
                                    },
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2,
                                    style: f == columns.first ? const TextStyle(fontWeight: FontWeight.w600) : null,
                                  ),
                                )),
                              DataCell(TextButton(
                                onPressed: () => _openUsage(r),
                                child: Text(
                                    '${r['usage_count']} class${r['usage_count'] == 1 ? '' : 'es'}'),
                              )),
                              DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                                if (kind == EntityKind.students)
                                  FilledButton.tonal(
                                    onPressed: () => nav.go(AppPage.pick, {'student': r['id']}),
                                    child: const Text('Pick schedule'),
                                  ),
                                if (kind == EntityKind.teachers)
                                  FilledButton.tonal(
                                    onPressed: () => nav.go(AppPage.teacherSlots, {'teacher': r['id']}),
                                    child: const Text('Schedule'),
                                  ),
                                if (reportType case final type?)
                                  TextButton(
                                    onPressed: () => nav.go(AppPage.reports, {'type': type, 'id': r['id']}),
                                    child: const Text('Report'),
                                  ),
                                IconButton(
                                  tooltip: 'Edit',
                                  icon: const Icon(Icons.edit_outlined, size: 20),
                                  onPressed: () => showRecordForm(context, kind, row: r),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  icon: const Icon(Icons.delete_outline, size: 20, color: kDanger),
                                  onPressed: () => _delete(r),
                                ),
                              ])),
                            ]),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text('${list.length} record${list.length == 1 ? '' : 's'}',
                            style: const TextStyle(color: kMuted)),
                      ),
                    ]),
        ),
      ],
    );
  }
}

Future<void> showRecordForm(BuildContext context, EntityKind kind, {Map<String, Object?>? row}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _RecordFormDialog(repo: AppScope.of(context).repo, kind: kind, row: row),
  );
}

class _RecordFormDialog extends StatefulWidget {
  const _RecordFormDialog({required this.repo, required this.kind, this.row});
  final Repository repo;
  final EntityKind kind;
  final Map<String, Object?>? row;

  @override
  State<_RecordFormDialog> createState() => _RecordFormDialogState();
}

class _RecordFormDialogState extends State<_RecordFormDialog> {
  final formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> text = {
    for (final f in widget.kind.fields)
      if (!const [FieldKind.choice, FieldKind.room, FieldKind.time].contains(f.kind))
        f.key: TextEditingController(text: '${widget.row?[f.key] ?? f.defaultValue ?? ''}'),
  };
  late final Map<String, String> choice = {
    for (final f in widget.kind.fields)
      if (f.kind == FieldKind.choice)
        f.key: switch ('${widget.row?[f.key] ?? ''}') {
          '' => '${f.defaultValue ?? f.options.first}',
          final v => v,
        }
      else if (f.kind == FieldKind.room)
        f.key: '${widget.row?[f.key] ?? ''}'
      else if (f.kind == FieldKind.time)
        f.key: '${widget.row?[f.key] ?? f.defaultValue ?? ''}',
  };
  List<Room>? rooms; // for room fields
  String? error;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.kind.fields.any((f) => f.kind == FieldKind.room)) {
      widget.repo.rooms().then((r) {
        if (mounted) setState(() => rooms = r);
      }, onError: (Object e) {
        if (mounted) setState(() => error = '$e');
      });
    }
  }

  @override
  void dispose() {
    for (final c in text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!formKey.currentState!.validate()) return;
    setState(() => (saving = true, error = null));
    try {
      await widget.repo.saveRecord(widget.kind, widget.row?['id'] as int?, {
        for (final e in text.entries) e.key: e.value.text,
        ...choice,
      });
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, '${widget.kind.singular} ${widget.row == null ? 'added' : 'updated'}.', success: true);
    } on RepoException catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget _field(FieldDef f) {
    final label = '${f.label}${f.required ? ' *' : ''}';
    String? validator(String? v) {
      final value = v?.trim() ?? '';
      if (f.required && value.isEmpty) return '${f.label} is required.';
      if (f.kind == FieldKind.integer && value.isNotEmpty) {
        final n = int.tryParse(value);
        if (n == null || n < f.min || n > f.max) return 'Enter ${f.min}–${f.max}.';
      }
      return null;
    }

    switch (f.kind) {
      case FieldKind.time:
        final value = choice[f.key]!;
        final valid = kTimePattern.hasMatch(value);
        return FormField<String>(
          initialValue: value,
          validator: (_) => f.required && !kTimePattern.hasMatch(choice[f.key]!) ? '${f.label} is required.' : null,
          builder: (state) => InkWell(
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: valid
                    ? TimeOfDay(hour: minutesOf(value) ~/ 60, minute: minutesOf(value) % 60)
                    : const TimeOfDay(hour: 7, minute: 30),
                helpText: f.label,
              );
              if (picked == null) return;
              setState(() => choice[f.key] = hhmm(picked.hour, picked.minute));
              state.didChange(choice[f.key]);
            },
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                errorText: state.errorText,
                suffixIcon: const Icon(Icons.schedule, size: 18),
              ),
              child: Text(valid ? fmtTime(value) : 'Select…', style: TextStyle(color: valid ? null : kMuted)),
            ),
          ),
        );
      case FieldKind.room:
        final list = rooms;
        if (list == null) return const LinearProgressIndicator();
        final current = int.tryParse(choice[f.key]!);
        return DropdownButtonFormField<int>(
          initialValue: list.any((r) => r.id == current) ? current : null,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            helperText: 'All of this instructor\'s classes meet in this room.',
          ),
          hint: const Text('Select room…'),
          items: [for (final r in list) DropdownMenuItem(value: r.id, child: Text(r.label))],
          onChanged: (v) => choice[f.key] = '${v ?? ''}',
          validator: (v) => f.required && v == null ? '${f.label} is required.' : null,
        );
      case FieldKind.choice:
        final current = choice[f.key]!;
        final options = f.options.contains(current) ? f.options : [current, ...f.options];
        return DropdownButtonFormField<String>(
          initialValue: current,
          decoration: InputDecoration(labelText: label),
          isExpanded: true,
          items: [
            for (final o in options)
              DropdownMenuItem(
                value: o,
                child: Text(f.optionLabels[o] == null ? o : '$o – ${f.optionLabels[o]}', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => choice[f.key] = v ?? current,
        );
      case FieldKind.integer:
        return TextFormField(
          controller: text[f.key],
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label),
          validator: validator,
        );
      case FieldKind.multiline:
      case FieldKind.text:
        return TextFormField(
          controller: text[f.key],
          maxLength: f.maxLength,
          maxLines: f.kind == FieldKind.multiline ? 3 : 1,
          decoration: InputDecoration(labelText: label, hintText: f.hint, counterText: ''),
          validator: validator,
          onFieldSubmitted: f.kind == FieldKind.text ? (_) => _save() : null,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.row == null ? 'Add' : 'Edit'} ${widget.kind.singular}'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (error != null) ...[ErrorBox(error!), const SizedBox(height: 14)],
              for (final f in widget.kind.fields) ...[_field(f), const SizedBox(height: 14)],
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: saving ? null : _save,
          child: Text(widget.row == null ? 'Add ${widget.kind.singular.toLowerCase()}' : 'Save changes'),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../data/models.dart';
import '../data/repository.dart';

const kDanger = Color(0xFFD92D20);
const kDangerSoft = Color(0xFFFDECEA);
const kSuccess = Color(0xFF12805C);
const kSuccessSoft = Color(0xFFE6F6EF);
const kMuted = Color(0xFF667085);
const kBorder = Color(0xFFE3E7EF);
const kConflictRow = Color(0xFFFFF4F2);

/// Gives a page `repo` and calls [reload] once and again whenever the data changes.
mixin RepoListener<T extends StatefulWidget> on State<T> {
  late Repository repo;
  bool _attached = false;

  Future<void> reload();

  /// A failed load is shown once, by [ConnectionBanner], rather than by every page.
  void _reload() => reload().catchError((Object e) => debugPrint('Reload failed: $e'));

  void _onChange() {
    if (mounted) _reload();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_attached) {
      _attached = true;
      repo = AppScope.of(context).repo;
      repo.addListener(_onChange);
      _reload();
    }
  }

  @override
  void dispose() {
    if (_attached) repo.removeListener(_onChange);
    super.dispose();
  }
}

/// Red strip above every page while the database can't be read, with a Retry button.
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return ValueListenableBuilder<String?>(
      valueListenable: repo.connectionError,
      builder: (context, error, _) => error == null
          ? const SizedBox.shrink()
          : Material(
              color: kDangerSoft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(children: [
                  const Icon(Icons.cloud_off, color: kDanger),
                  const SizedBox(width: 12),
                  Expanded(child: Text(error, style: const TextStyle(color: kDanger))),
                  TextButton(onPressed: repo.refresh, child: const Text('Retry')),
                ]),
              ),
            ),
    );
  }
}

class Debouncer {
  Debouncer([this.delay = const Duration(milliseconds: 250)]);
  final Duration delay;
  Timer? _t;
  void call(VoidCallback fn) {
    _t?.cancel();
    _t = Timer(delay, fn);
  }

  void dispose() => _t?.cancel();
}

/// Standard page layout: scrolling body with a title row.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.title, this.subtitle, this.actions = const [], required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          runSpacing: 12,
          spacing: 16,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: const TextStyle(color: kMuted)),
              ],
            ]),
            if (actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ),
        const SizedBox(height: 20),
        ...children,
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.padding = EdgeInsets.zero});
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null)
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: kBorder))),
            child: Row(children: [
              Expanded(child: Text(title!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
              ?trailing,
            ]),
          ),
        Padding(padding: padding, child: child),
      ]),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.onTap, this.alert, this.width = 165});
  final String label;
  final int value;
  final VoidCallback? onTap;

  /// true = red, false = green, null = neutral.
  final bool? alert;
  final double width;

  @override
  Widget build(BuildContext context) {
    final color = alert == null ? null : (alert! ? kDanger : kSuccess);
    return SizedBox(
      width: width,
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: kMuted, fontSize: 13)),
              const SizedBox(height: 4),
              Text('$value', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: color)),
            ]),
          ),
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, required this.background});
  final String text;
  final Color color;
  final Color background;

  factory Pill.conflict(ConflictType t) => switch (t) {
        ConflictType.teacher => Pill('INSTRUCTOR', color: const Color(0xFF6941C6), background: const Color(0xFFF1ECFD)),
        ConflictType.room => Pill('ROOM', color: const Color(0xFFB54708), background: const Color(0xFFFEF3E6)),
        ConflictType.section => Pill('SECTION', color: const Color(0xFF0E7C86), background: const Color(0xFFE5F6F7)),
        ConflictType.student => Pill('TIME OVERLAP', color: kDanger, background: kDangerSoft),
      };

  factory Pill.ok([String text = 'OK']) => Pill(text, color: kSuccess, background: kSuccessSoft);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .4)),
    );
  }
}

Widget conflictPills(List<ConflictType> types) => types.isEmpty
    ? Pill.ok()
    : Wrap(spacing: 4, runSpacing: 4, children: [for (final t in types) Pill.conflict(t)]);

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
      );
}

/// A DataTable that fills the width and scrolls horizontally when it doesn't fit.
class WideTable extends StatelessWidget {
  const WideTable({super.key, required this.columns, required this.rows});
  final List<DataColumn> columns;
  final List<DataRow> rows;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: c.maxWidth),
          child: DataTable(
            columnSpacing: 22,
            horizontalMargin: 16,
            dataRowMinHeight: 44,
            dataRowMaxHeight: 64,
            columns: columns,
            rows: rows,
          ),
        ),
      ),
    );
  }
}

/// Dropdown with an "All …"/placeholder entry for null.
class Picker<T> extends StatelessWidget {
  const Picker({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.nullLabel,
    this.width = 190,
  });

  final String label;
  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final String? nullLabel;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final field = DropdownButtonFormField<T?>(
      key: ValueKey('$label=$value'),
      initialValue: items.any((i) => i.$1 == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        if (nullLabel != null) DropdownMenuItem<T?>(value: null, child: Text(nullLabel!)),
        for (final (v, text) in items)
          DropdownMenuItem<T?>(value: v, child: Text(text, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: onChanged,
    );
    return width == null ? field : SizedBox(width: width, child: field);
  }
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = 'Delete',
  bool danger = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Text(message)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: kDanger) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void showMessage(BuildContext context, String message, {bool error = false, bool success = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      width: 440,
      backgroundColor: error ? kDanger : (success ? kSuccess : null),
      duration: Duration(seconds: error ? 6 : 3),
    ));
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: kDangerSoft, borderRadius: BorderRadius.circular(8)),
        child: Text(message, style: const TextStyle(color: Color(0xFF912018))),
      );
}

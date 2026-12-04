import 'dart:async';

/// A failure reported by the database. [code] is the PostgreSQL error code when there is one
/// (23505 = duplicate key, 23503 = still referenced), or 'network' when it could not be reached.
class BackendException implements Exception {
  BackendException(this.code, this.message);
  final String code;
  final String message;

  bool get isDuplicate => code == '23505';
  bool get isStillReferenced => code == '23503';
  bool get isNetwork => code == 'network';

  @override
  String toString() => message;
}

/// Table-level storage used by the repository. Every table has an integer `id` primary key,
/// except `settings` (keyed by `key`).
abstract class Backend {
  /// Where the data lives, shown under Dashboard -> Data.
  String get description;

  /// Every row of [table].
  Future<List<Map<String, Object?>>> selectAll(String table);

  /// Inserts [rows] and returns their new ids, in the same order.
  Future<List<int>> insert(String table, List<Map<String, Object?>> rows);

  /// Updates the row with [id]; false when there is no such row.
  Future<bool> update(String table, int id, Map<String, Object?> values);

  /// Deletes the rows whose columns equal every value in [match].
  Future<void> delete(String table, Map<String, Object> match);

  /// Deletes every row of [table].
  Future<void> deleteAll(String table);

  /// Inserts or replaces the row whose [keyColumn] equals the one in [row].
  Future<void> upsert(String table, Map<String, Object?> row, {required String keyColumn});

  /// Fires when another device changes the data (if the backend supports it).
  Stream<void> get remoteChanges => const Stream.empty();

  Future<void> close() async {}
}

/// In-memory tables, for tests and for trying the app without a connection.
/// Does not enforce constraints; the repository validates before writing.
class MemoryBackend extends Backend {
  final Map<String, List<Map<String, Object?>>> _tables = {};
  final Map<String, int> _nextId = {};

  @override
  String get description => 'In memory (not saved)';

  List<Map<String, Object?>> _table(String t) => _tables.putIfAbsent(t, () => []);

  @override
  Future<List<Map<String, Object?>>> selectAll(String table) async =>
      [for (final r in _table(table)) Map.of(r)];

  @override
  Future<List<int>> insert(String table, List<Map<String, Object?>> rows) async {
    final ids = <int>[];
    for (final r in rows) {
      final id = (r['id'] as int?) ?? (_nextId[table] = (_nextId[table] ?? 0) + 1);
      _table(table).add({...r, 'id': id});
      ids.add(id);
    }
    return ids;
  }

  @override
  Future<bool> update(String table, int id, Map<String, Object?> values) async {
    final row = _table(table).where((r) => r['id'] == id).firstOrNull;
    if (row == null) return false;
    row.addAll(values);
    return true;
  }

  @override
  Future<void> delete(String table, Map<String, Object> match) async =>
      _table(table).removeWhere((r) => match.entries.every((m) => r[m.key] == m.value));

  @override
  Future<void> deleteAll(String table) async => _table(table).clear();

  @override
  Future<void> upsert(String table, Map<String, Object?> row, {required String keyColumn}) async {
    _table(table).removeWhere((r) => r[keyColumn] == row[keyColumn]);
    _table(table).add(Map.of(row));
  }
}

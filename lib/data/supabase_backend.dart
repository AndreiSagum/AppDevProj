import 'dart:async';

import 'package:supabase/supabase.dart';

import 'backend.dart';

/// Stores the data in a Supabase (PostgreSQL) project through its REST API.
/// Tables are created by supabase/schema.sql.
class SupabaseBackend extends Backend {
  SupabaseBackend({required this.url, required String key}) : client = SupabaseClient(url, key);

  final String url;
  final SupabaseClient client;
  RealtimeChannel? _channel;
  StreamController<void>? _changes;

  static const _pageSize = 1000; // Supabase returns at most 1000 rows per request by default
  static const _tables = [
    'subjects', 'teachers', 'rooms', 'sections', 'teacher_slots', 'schedules', 'students', 'enrollments', 'settings',
  ];

  @override
  String get description => 'Supabase project database\n$url';

  Future<T> _run<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PostgrestException catch (e) {
      throw BackendException(e.code ?? 'error', _postgrestMessage(e));
    } on BackendException {
      rethrow;
    } catch (e) {
      // Socket, TLS, timeout and HTTP client errors all mean the database could not be reached.
      throw BackendException('network', 'Could not reach the database. Check the internet connection. ($e)');
    }
  }

  static String _postgrestMessage(PostgrestException e) {
    if (e.code == '42P01' || e.code == 'PGRST205') {
      return 'The database tables are missing. Run supabase/schema.sql in the Supabase SQL Editor.';
    }
    if (e.code == '42501') return 'The database refused access (row-level security). Run supabase/schema.sql again.';
    return e.message;
  }

  @override
  Future<List<Map<String, Object?>>> selectAll(String table) => _run(() async {
        final rows = <Map<String, Object?>>[];
        final order = table == 'settings' ? 'key' : 'id';
        for (var from = 0;; from += _pageSize) {
          final page = await client.from(table).select().order(order, ascending: true).range(from, from + _pageSize - 1);
          rows.addAll(page);
          if (page.length < _pageSize) return rows;
        }
      });

  @override
  Future<List<int>> insert(String table, List<Map<String, Object?>> rows) => _run(() async {
        final ids = <int>[];
        for (var i = 0; i < rows.length; i += 500) {
          final chunk = rows.sublist(i, i + 500 > rows.length ? rows.length : i + 500);
          final inserted = await client.from(table).insert(chunk).select('id');
          ids.addAll(inserted.map((r) => (r['id'] as num).toInt()));
        }
        return ids;
      });

  @override
  Future<bool> update(String table, int id, Map<String, Object?> values) => _run(() async {
        final rows = await client.from(table).update(values).eq('id', id).select('id');
        return rows.isNotEmpty;
      });

  @override
  Future<void> delete(String table, Map<String, Object> match) =>
      _run(() async => await client.from(table).delete().match(match));

  @override
  Future<void> deleteAll(String table) =>
      _run(() async => await client.from(table).delete().gte('id', 0)); // the API refuses deletes without a filter

  @override
  Future<void> upsert(String table, Map<String, Object?> row, {required String keyColumn}) =>
      _run(() async => await client.from(table).upsert(row, onConflict: keyColumn));

  /// Change events from Supabase Realtime, so screens refresh when someone else edits the data.
  @override
  Stream<void> get remoteChanges {
    if (_changes == null) {
      _changes = StreamController<void>.broadcast();
      var channel = client.channel('class-scheduling-changes');
      for (final t in _tables) {
        channel = channel.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: t,
          callback: (_) => _changes?.add(null),
        );
      }
      _channel = channel..subscribe();
    }
    return _changes!.stream;
  }

  @override
  Future<void> close() async {
    final channel = _channel;
    if (channel != null) await client.removeChannel(channel);
    await _changes?.close();
    await client.dispose();
  }
}

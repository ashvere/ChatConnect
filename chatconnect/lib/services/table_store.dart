import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

typedef Row = Map<String, dynamic>;

/// Thin access to database tables, so each service is written once and
/// works both with Supabase and in the offline demo ([MemoryTableStore]).
/// Access rules are enforced by the database (RLS), not here.
abstract class TableStore {
  String? get uid;

  /// All rows the user may see (optionally where [column] = [value]), live.
  Stream<List<Row>> watch(
    String table, {
    List<String> key = const ['id'],
    String? column,
    Object? value,
  });

  Future<List<Row>> select(
    String table, {
    Map<String, Object> match = const {},
    String? orderBy,
    int limit = 1000,
  });

  /// Every row with [column] between [from] and [to], fetched in pages.
  Future<List<Row>> selectRange(
    String table,
    String column,
    DateTime from,
    DateTime to,
  );

  Future<void> insert(String table, Row row);
  Future<void> upsert(String table, Row row, {required String onConflict});

  /// Returns the rows that changed. Null in [match] means "is null".
  Future<List<Row>> update(
    String table,
    Map<String, Object?> match,
    Row values,
  );
  Future<void> delete(String table, Map<String, Object> match);
  Future<dynamic> rpc(String name, [Row params = const {}]);
}

class SupabaseTableStore implements TableStore {
  SupabaseTableStore(this._client);

  final SupabaseClient _client;

  @override
  String? get uid => _client.auth.currentUser?.id;

  @override
  Stream<List<Row>> watch(
    String table, {
    List<String> key = const ['id'],
    String? column,
    Object? value,
  }) {
    final s = _client.from(table).stream(primaryKey: key);
    return column == null ? s : s.eq(column, value!);
  }

  @override
  Future<List<Row>> select(
    String table, {
    Map<String, Object> match = const {},
    String? orderBy,
    int limit = 1000,
  }) async {
    final q = _client.from(table).select().match(match);
    return orderBy == null
        ? await q.limit(limit)
        : await q.order(orderBy, ascending: false).limit(limit);
  }

  @override
  Future<List<Row>> selectRange(
    String table,
    String column,
    DateTime from,
    DateTime to,
  ) async {
    const page = 1000;
    final all = <Row>[];
    while (true) {
      final rows = await _client
          .from(table)
          .select()
          .gte(column, from.toUtc().toIso8601String())
          .lt(column, to.toUtc().toIso8601String())
          .order(column)
          .order('id')
          .range(all.length, all.length + page - 1);
      all.addAll(rows);
      if (rows.length < page) return all;
    }
  }

  @override
  Future<void> insert(String table, Row row) async =>
      await _client.from(table).insert(row);

  @override
  Future<void> upsert(
    String table,
    Row row, {
    required String onConflict,
  }) async => await _client.from(table).upsert(row, onConflict: onConflict);

  @override
  Future<List<Row>> update(
    String table,
    Map<String, Object?> match,
    Row values,
  ) async {
    var q = _client.from(table).update(values);
    match.forEach((column, value) {
      q = value == null ? q.isFilter(column, null) : q.eq(column, value);
    });
    return await q.select();
  }

  @override
  Future<void> delete(String table, Map<String, Object> match) async =>
      await _client.from(table).delete().match(match);

  @override
  Future<dynamic> rpc(String name, [Row params = const {}]) async =>
      await _client.rpc(name, params: params);
}

/// In-memory tables for the offline demo.
class MemoryTableStore implements TableStore {
  MemoryTableStore({this.onRpc});

  /// Who is signed in; set by the app.
  String? Function()? currentUid;
  Future<dynamic> Function(String name, Row params)? onRpc;

  final _tables = <String, List<Row>>{};
  final _changes = StreamController<String>.broadcast();
  int _nextId = 1;

  List<Row> rows(String table) => _tables[table] ??= [];

  @override
  String? get uid => currentUid?.call();

  bool _matches(Row row, Map<String, Object?> match) =>
      match.entries.every((e) => row[e.key] == e.value);

  @override
  Stream<List<Row>> watch(
    String table, {
    List<String> key = const ['id'],
    String? column,
    Object? value,
  }) {
    late final StreamController<List<Row>> out;
    StreamSubscription<String>? sub;
    void emit() => out.add([
      for (final r in rows(table))
        if (column == null || r[column] == value) Map.of(r),
    ]);
    out = StreamController<List<Row>>(
      onListen: () {
        emit();
        sub = _changes.stream.where((t) => t == table).listen((_) => emit());
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  @override
  Future<List<Row>> select(
    String table, {
    Map<String, Object> match = const {},
    String? orderBy,
    int limit = 1000,
  }) async {
    final found = rows(table).where((r) => _matches(r, match)).toList();
    if (orderBy != null) {
      found.sort((a, b) => '${b[orderBy]}'.compareTo('${a[orderBy]}'));
    }
    return [for (final r in found.take(limit)) Map.of(r)];
  }

  @override
  Future<List<Row>> selectRange(
    String table,
    String column,
    DateTime from,
    DateTime to,
  ) async => rows(table).where((r) {
    final at = DateTime.parse(r[column] as String);
    return !at.isBefore(from) && at.isBefore(to);
  }).toList();

  /// Adds a row right away (seeding); [insert] is the async version.
  void add(String table, Row row) {
    rows(table).add({
      'id': 'mem-${_nextId++}',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      ...row,
    });
    _changes.add(table);
  }

  @override
  Future<void> insert(String table, Row row) async => add(table, row);

  @override
  Future<void> upsert(
    String table,
    Row row, {
    required String onConflict,
  }) async {
    final i = rows(table).indexWhere((r) => r[onConflict] == row[onConflict]);
    if (i == -1) return add(table, row);
    rows(table)[i].addAll(row);
    _changes.add(table);
  }

  @override
  Future<List<Row>> update(
    String table,
    Map<String, Object?> match,
    Row values,
  ) async {
    final changed = <Row>[];
    for (final r in rows(table)) {
      if (!_matches(r, match)) continue;
      r.addAll(values);
      changed.add(Map.of(r));
    }
    if (changed.isNotEmpty) _changes.add(table);
    return changed;
  }

  @override
  Future<void> delete(String table, Map<String, Object> match) async {
    rows(table).removeWhere((r) => _matches(r, match));
    _changes.add(table);
  }

  @override
  Future<dynamic> rpc(String name, [Row params = const {}]) async =>
      await onRpc?.call(name, params);

  void dispose() => _changes.close();
}

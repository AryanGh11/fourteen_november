import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:appwrite/appwrite.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:fourteen_november/services/appwrite/appwrite_service.dart';
import 'package:fourteen_november/services/appwrite/appwrite_constants.dart';

class GymRemote {
  const GymRemote();

  Future<Map<String, Map>> fetch(String table) async => {
    for (final row in await AppwriteService.listAllRows(table))
      row.$id: row.data,
  };

  Future<Map> create(String table, String id, Map data) async {
    final db = AppwriteService.I.tablesDB;
    try {
      return (await db.createRow(
        databaseId: AppwriteConstants.databaseId,
        tableId: table,
        rowId: id,
        data: data,
      )).data;
    } on AppwriteException catch (error) {
      // The first request may have succeeded before the connection dropped.
      if (error.code != 409) rethrow;
      return (await db.getRow(
        databaseId: AppwriteConstants.databaseId,
        tableId: table,
        rowId: id,
      )).data;
    }
  }
}

class GymRepository {
  GymRepository(this.box, this.userId, {this.remote = const GymRemote()});
  final GymRemote remote;
  final Box box;
  final String? userId;
  static const _database = AppwriteConstants.databaseId;
  bool _busy = false;

  // Only an explicit import can assign older, unowned entries to a profile.
  Iterable<Map> get localOnly => box.values.whereType<Map>().where(
    (row) =>
        row['userId'] == null &&
        (row['type'] == 'term' || row['type'] == 'log'),
  );

  Iterable<Map> entries(String type) => box.values.whereType<Map>().where(
    (row) =>
        row['type'] == type &&
        (row['userId'] == null || row['userId'] == userId),
  );

  Future<void> _run(Future<void> Function(String) action) async {
    if (_busy || userId == null) throw StateError('Gym unavailable');
    _busy = true;
    try {
      await action(userId!);
    } finally {
      _busy = false;
    }
  }

  String _key(String type, String id) => 'gym:$userId:$type:$id';

  Future<void> refresh() => _run(_refresh);

  Future<void> _refresh(String user) async {
    final fresh = <String, Map>{};
    for (final table in [AppwriteTables.gymTerms, AppwriteTables.gymLogs]) {
      final type = table == AppwriteTables.gymTerms ? 'term' : 'log';
      for (final row in (await remote.fetch(table)).entries) {
        if (row.value['userId'] != user) continue;
        final key = _key(type, row.key);
        fresh[key] = cacheEntry(type, key, row.key, row.value);
      }
    }
    final stale = box.keys
        .where(
          (key) =>
              key is String &&
              key.startsWith('gym:$user:') &&
              !fresh.containsKey(key),
        )
        .toList();
    await box.putAll(fresh);
    await box.deleteAll(stale);
  }

  static Map<String, dynamic> cacheEntry(
    String type,
    String key,
    String rowId,
    Map data,
  ) {
    final term = type == 'term';
    final start = DateTime.parse(data[term ? 'start' : 'date']);
    if (term &&
        (DateTime.parse(data['end']).isBefore(start) ||
            (data['total'] as int) <= 0 ||
            (data['weekly'] as int) <= 0)) {
      throw const FormatException('Invalid gym term');
    }
    return {
      'id': key,
      'type': type,
      'rowId': rowId,
      'userId': data['userId'],
      if (term) ...{
        'start': data['start'],
        'end': data['end'],
        'total': data['total'],
        'weekly': data['weekly'],
      } else
        'date': data['date'],
    };
  }

  static String day(DateTime date) => date.toIso8601String().substring(0, 10);

  Future<void> addLog(DateTime date) => _create('log', {'date': day(date)});

  Future<void> addTerm(DateTime start, DateTime end, int total, int weekly) =>
      _create('term', {
        'start': day(start),
        'end': day(end),
        'total': total,
        'weekly': weekly,
      });

  Future<void> _create(String type, Map<String, dynamic> fields) =>
      _run((user) => _upload(user, type, fields));

  Future<void> _upload(
    String user,
    String type,
    Map<String, dynamic> fields,
  ) async {
    final term = type == 'term';
    final data = {'userId': user, ...fields};
    final id = sha256
        .convert(utf8.encode('$user:${fields[term ? 'start' : 'date']}'))
        .toString()
        .substring(0, 32);
    final key = _key(type, id);
    final entry = cacheEntry(type, key, id, data);
    final saved = await remote.create(
      term ? AppwriteTables.gymTerms : AppwriteTables.gymLogs,
      id,
      data,
    );
    if (!data.keys.every((k) => saved[k] == data[k])) {
      throw StateError('Gym row differs from the submitted entry');
    }
    await box.put(key, entry);
  }

  Future<void> importLocal() => _run((user) async {
    await _refresh(user);
    for (final row in localOnly.toList()) {
      final type = row['type'] as String;
      final term = type == 'term';
      final fields = <String, dynamic>{
        for (final key in term ? ['start', 'end'] : ['date'])
          key: day(DateTime.parse(row[key])),
        if (term) ...{'total': row['total'], 'weekly': row['weekly']},
      };
      final matches = entries(type).where(
        (other) =>
            other['userId'] == user &&
            (term
                ? other['start'].compareTo(fields['end']) <= 0 &&
                      other['end'].compareTo(fields['start']) >= 0
                : other['date'] == fields['date']),
      );
      if (matches.isEmpty) {
        await _upload(user, type, fields);
      } else if (!matches.any(
        (other) => fields.keys.every((k) => other[k] == fields[k]),
      )) {
        // Preserve conflicting terms for the owner to resolve.
        continue;
      }
      await box.delete(row['id']);
    }
  });

  Future<void> deleteLog(Map log) async {
    if (log['userId'] == null) return box.delete(log['id']);
    await _run((user) async {
      if (log['userId'] != user) throw StateError('Unexpected gym owner');
      try {
        await AppwriteService.I.tablesDB.deleteRow(
          databaseId: _database,
          tableId: AppwriteTables.gymLogs,
          rowId: log['rowId'],
        );
      } on AppwriteException catch (error) {
        if (error.type != 'row_not_found') rethrow;
      }
      await box.delete(log['id']);
    });
  }
}

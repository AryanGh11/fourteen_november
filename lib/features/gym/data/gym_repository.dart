import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:appwrite/appwrite.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:fourteen_november/services/appwrite/appwrite_service.dart';
import 'package:fourteen_november/services/appwrite/appwrite_constants.dart';

class GymRepository {
  GymRepository(this.box, this.userId);
  final Box box;
  final String? userId;
  static const _database = AppwriteConstants.databaseId;
  bool _busy = false;

  // Older device-only entries have no owner. Never upload or prune them.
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

  Future<void> refresh() => _run((user) async {
    final fresh = <String, Map>{};
    for (final table in [AppwriteTables.gymTerms, AppwriteTables.gymLogs]) {
      final type = table == AppwriteTables.gymTerms ? 'term' : 'log';
      for (final row in await AppwriteService.listAllRows(table)) {
        if (row.data['userId'] != user) continue;
        final key = _key(type, row.$id);
        fresh[key] = cacheEntry(type, key, row.$id, row.data);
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
  });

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
      _run((user) async {
        final term = type == 'term';
        final data = {'userId': user, ...fields};
        // Concurrent attempts for the same day must compete for one row.
        final id = sha256
            .convert(utf8.encode('$user:${fields[term ? 'start' : 'date']}'))
            .toString()
            .substring(0, 32);
        final key = _key(type, id);
        final entry = cacheEntry(type, key, id, data);
        await AppwriteService.I.tablesDB.createRow(
          databaseId: _database,
          tableId: term ? AppwriteTables.gymTerms : AppwriteTables.gymLogs,
          rowId: id,
          data: data,
        );
        await box.put(key, entry);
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

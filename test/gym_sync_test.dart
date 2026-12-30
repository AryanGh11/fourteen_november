import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:fourteen_november/features/gym/data/gym_repository.dart';

class _Remote extends GymRemote {
  final tables = <String, Map<String, Map>>{};
  bool failLogs = false;

  @override
  Future<Map<String, Map>> fetch(String table) async => tables[table] ?? {};

  @override
  Future<Map> create(String table, String id, Map data) async {
    if (failLogs && table == 'gym_logs') throw StateError('offline');
    return (tables[table] ??= {}).putIfAbsent(id, () => data);
  }
}

void main() {
  test(
    'import resumes after partial failure and keeps other profiles separate',
    () async {
      final box = await Hive.openBox('gymimport', bytes: Uint8List(0));
      addTearDown(box.close);
      final remote = _Remote()..failLogs = true;
      final repo = GymRepository(box, 'me', remote: remote);
      await box.put('a', {
        'id': 'a',
        'type': 'term',
        'start': '2026-12-15T00:00:00.000',
        'end': '2027-01-14T00:00:00.000',
        'total': 12,
        'weekly': 3,
      });
      await box.put('b', {
        'id': 'b',
        'type': 'log',
        'date': '2026-12-21T00:00:00.000',
      });
      await repo.refresh();
      expect(remote.tables, isEmpty);
      await expectLater(repo.importLocal(), throwsStateError);
      expect(repo.localOnly.single['id'], 'b');
      expect(remote.tables['gym_terms']!.values.single['start'], '2026-12-15');
      remote.failLogs = false;
      await repo.addLog(DateTime(2026, 12, 21));
      await repo.importLocal();
      expect(repo.localOnly, isEmpty);
      expect(repo.entries('log'), hasLength(1));
      expect(remote.tables['gym_logs']!.values.single, {
        'userId': 'me',
        'date': '2026-12-21',
      });
      final other = GymRepository(box, 'other', remote: remote);
      await other.refresh();
      expect(other.entries('log'), isEmpty);
      expect(repo.entries('term'), hasLength(1));
    },
  );

  test('conflicting remote terms never replace local history', () async {
    final box = await Hive.openBox('gymconflict', bytes: Uint8List(0));
    addTearDown(box.close);
    final remote = _Remote();
    final repo = GymRepository(box, 'me', remote: remote);
    await repo.addTerm(DateTime(2026, 11, 1), DateTime(2026, 12, 1), 12, 3);
    await box.put('a', {
      'id': 'a',
      'type': 'term',
      'start': '2026-11-12',
      'end': '2026-12-12',
      'total': 16,
      'weekly': 4,
    });
    await repo.importLocal();
    expect(repo.localOnly.single['total'], 16);
    expect(remote.tables['gym_terms']!.values.single['total'], 12);
  });
}

import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:appwrite/appwrite.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:fourteen_november/features/user/user.dart';
import 'package:fourteen_november/services/hive/hive_service.dart';
import 'package:fourteen_november/features/habits/domain/habit.dart';
import 'package:fourteen_november/services/appwrite/appwrite_service.dart';
import 'package:fourteen_november/services/appwrite/appwrite_constants.dart';
import 'package:fourteen_november/features/habits/data/habit_notifications.dart';

class HabitLogConflict implements Exception {
  final bool habitChanged;
  const HabitLogConflict({this.habitChanged = false});
}

class HabitEditConflict implements Exception {
  const HabitEditConflict();
}

extension HabitDefinition on Habit {
  String get snapshot => jsonEncode(toMap());
}

class HabitRemote {
  static Map<String, dynamic> habitColumns(Map data) =>
      Habit.fromMap(data).toMap()..remove('id');

  static Map<String, dynamic> logColumns(Map data) {
    final parts = (data['key'] as String).split(':');
    return {
      'habitId': parts[0],
      'date': parts[1],
      'userId': parts[2] == '*' ? null : parts[2],
      'actorId': data['actor'] ?? parts[2],
      'count': data['count'],
      'skipped': data['skipped'],
      'revision': data['revision'],
    };
  }

  static Map<String, dynamic> logFromRow(Map data) => {
    'key': "${data['habitId']}:${data['date']}:${data['userId'] ?? '*'}",
    if (data['userId'] == null) 'actor': data['actorId'],
    'count': data['count'],
    'skipped': data['skipped'],
    'revision': data['revision'],
  };

  static Habit habitFromRow(String id, Map data) {
    final habit = Habit.fromMap({...data, 'id': id});
    if (!habit.shared) throw const FormatException('Invalid shared habit');
    return habit;
  }

  // An immutable row per revision makes concurrent writes compete for one ID.
  // Revision zero is the original unversioned row, if present.
  static String logId(String key, int revision) {
    final value = revision == 0 ? key : '$key:$revision';
    return sha256.convert(utf8.encode(value)).toString().substring(0, 32);
  }

  static void mergeLog(Map<String, Map> result, String id, Map data) {
    final key = "log:${data['key']}";
    final int revision = data['revision'] ?? 0;
    if (revision < 0 || logId(key, revision) != id) {
      throw const FormatException('Invalid shared check-in ID');
    }
    final previous = result[key];
    // Keep each writer's latest revision even when a partner has since added
    // another check-in. The server can return immutable rows in any order.
    final Map<String, int> writers = previous?['_writers'] ?? {};
    final actor = data['actor'];
    if (actor != null && revision > (writers[actor] ?? -1)) {
      writers[actor] = revision;
    }
    if (revision > (previous?['revision'] ?? -1)) {
      result[key] = {...data, '_writers': writers};
    }
  }

  Future<Habit> fetchHabit(String id) async {
    final row = await AppwriteService.I.tablesDB.getRow(
      databaseId: AppwriteConstants.databaseId,
      tableId: AppwriteTables.habits,
      rowId: id,
    );
    return habitFromRow(row.$id, row.data);
  }

  Future<Map<String, Map>> fetch() async {
    final result = <String, Map>{};
    for (final table in [AppwriteTables.habits, AppwriteTables.habitLogs]) {
      final rows = await AppwriteService.listAllRows(table);
      for (final row in rows) {
        if (table == AppwriteTables.habits) {
          final habit = habitFromRow(row.$id, row.data);
          result['habit:${habit.id}'] = habit.toMap();
        } else {
          mergeLog(result, row.$id, logFromRow(row.data));
        }
      }
    }
    return result;
  }

  Future<void> put(String key, Map data) async {
    final db = AppwriteService.I.tablesDB;
    if (key.startsWith('log:')) {
      try {
        await db.createRow(
          databaseId: AppwriteConstants.databaseId,
          tableId: AppwriteTables.habitLogs,
          rowId: logId(key, data['revision']),
          data: logColumns(data),
        );
      } on AppwriteException catch (error) {
        if (error.code == 409) throw const HabitLogConflict();
        rethrow;
      }
      return;
    }
    await db.upsertRow(
      databaseId: AppwriteConstants.databaseId,
      tableId: AppwriteTables.habits,
      rowId: data['id'],
      data: habitColumns(data),
    );
  }
}

class HabitRepository extends ChangeNotifier {
  final String user;
  final String? partner;
  final Box? cache;
  final HabitRemote? remote;
  final HabitNotifications? notifications;
  final Map<String, Habit> habits = {};
  final Map<String, HabitLog> logs = {};
  final Map<String, HabitReminders> reminders = {};
  final DateTime Function() clock;
  bool syncing = false;
  bool saving = false;
  bool syncFailed = false;
  bool reminderFailed = false;

  // Screens have separate repositories but write into the same Hive box.
  static final _syncs = Expando<Object>();
  final _refreshToken = Object();

  void cancelRefresh() {
    if (_syncs[cache ?? this] == _refreshToken) _syncs[cache ?? this] = null;
  }

  HabitRepository({
    required this.user,
    this.partner,
    this.cache,
    this.remote,
    this.notifications,
    this.clock = DateTime.now,
  }) {
    if (cache == null) return;
    final keys = cache!.keys.cast<String>();
    for (final key in keys.where((k) => k.startsWith('habit:'))) {
      _read(key, cache!.get(key) as Map);
    }
    for (final key in keys) {
      if (key.startsWith('log:') && habits.containsKey(key.split(':')[1]) ||
          key.startsWith('alarm:$user:')) {
        _read(key, cache!.get(key) as Map);
      }
    }
  }

  static HabitRepository? current() {
    final user = UserProviderService().current?.id;
    if (user == null) return null;
    return HabitRepository(
      user: user,
      partner: UserRepository()
          .getAll()
          .where((u) => u.id != user)
          .firstOrNull
          ?.id,
      cache: Hive.box(HiveService.habitsBoxKey),
      remote: HabitRemote(),
      notifications: HabitNotifications(),
    );
  }

  void _read(String key, Map data) {
    if (key.startsWith('habit:')) {
      final habit = Habit.fromMap(data);
      if (habit.shared || habit.owner == user) habits[habit.id] = habit;
    } else if (key.startsWith('log:')) {
      logs[key.substring(4)] = HabitLog.fromMap(data);
    } else if (key.startsWith('alarm:$user:')) {
      reminders[key.split(':').last] = HabitReminders.fromMap(data);
    }
  }

  DateTime get today => habitDay(clock());
  HabitProgress progress(Habit habit, [String? id]) =>
      HabitProgress(habit, id ?? user, logs);
  HabitReminders alarm(Habit h) => reminders[h.id] ?? const HabitReminders();

  // Public tables must never replace a personal record, including one
  // belonging to a different profile in the same Hive box.
  void _validateShared(Map<String, Map> entries) {
    final shared = <String, Habit>{};
    final people = {user, ?partner};
    for (final entry in entries.entries) {
      if (!entry.key.startsWith('habit:')) continue;
      final h = Habit.fromMap(entry.value);
      final cached = cache?.get(entry.key);
      if (!h.shared ||
          entry.key != 'habit:${h.id}' ||
          !people.contains(h.owner) ||
          habits[h.id]?.shared == false ||
          cached != null && cached['assignment'] == Assignment.personal.name) {
        throw const FormatException('Unexpected shared habit');
      }
      shared[h.id] = h;
    }
    for (final entry in entries.entries) {
      if (entry.key.startsWith('habit:')) continue;
      final parts = entry.key.split(':');
      if (parts.length != 4 ||
          parts.first != 'log' ||
          entry.key != "log:${entry.value['key']}") {
        throw const FormatException('Unexpected check-in key');
      }
      final h = shared[parts[1]];
      final d = DateTime.tryParse(parts[2]);
      final log = HabitLog.fromMap(entry.value);
      if (h == null ||
          d == null ||
          d.dateKey != parts[2] ||
          entry.value['actor'] != null &&
              !people.contains(entry.value['actor']) ||
          (h.together ? parts.last != '*' : !people.contains(parts.last)) ||
          log.count < 0 ||
          log.count > 999) {
        throw const FormatException('Unexpected shared check-in');
      }
    }
  }

  Future<void> refresh() async {
    if (syncing || saving || remote == null) return;
    syncing = true;
    notifyListeners();
    try {
      await _syncShared(token: _refreshToken);
    } catch (_) {
      if (_syncs[cache ?? this] == _refreshToken) syncFailed = true;
    } finally {
      cancelRefresh();
      syncing = false;
      notifyListeners();
    }
  }

  Future<Map<String, Map>?> _syncShared({Object? token}) async {
    token ??= Object();
    _syncs[cache ?? this] = token;
    final shared = await remote!.fetch().timeout(const Duration(seconds: 15));
    if (_syncs[cache ?? this] != token) return null;
    _validateShared(shared);
    await cache?.putAll(shared);
    if (_syncs[cache ?? this] != token) return null;
    shared.forEach(_read);
    syncFailed = false;
    notifyListeners();
    await reschedule();
    return _syncs[cache ?? this] == token ? shared : null;
  }

  Future<void> save(
    Habit habit,
    HabitReminders settings, {
    String? original,
  }) async {
    final previous = habits[habit.id];
    if (previous != null && previous.assignment != habit.assignment ||
        !habit.shared && habit.owner != user ||
        habit.title.trim().isEmpty) {
      throw ArgumentError('Invalid habit');
    }
    final key = 'habit:${habit.id}';
    final data = habit.toMap();
    Habit.fromMap(data);
    final current = previous?.snapshot;
    final expected = original ?? current;
    final changed = expected != jsonEncode(data);
    if (changed && expected != current) throw const HabitEditConflict();
    await _write(
      habit.shared && changed,
      {if (changed) key: data, 'alarm:$user:${habit.id}': settings.toMap()},
      request: settings.minutes.isNotEmpty,
      expectedDefinition: expected,
    );
  }

  Future<void> record(
    Habit habit,
    DateTime day,
    HabitLog log, {
    HabitLog? expectedLog,
    bool correction = false,
  }) async {
    final definition = habit.snapshot;
    if (habits[habit.id]?.snapshot != definition) {
      throw const HabitLogConflict(habitChanged: true);
    }
    if (day.isAfter(today) ||
        !habit.due(day) ||
        log.count < 0 ||
        log.count > habit.target ||
        (!habit.shared && habit.owner != user)) {
      throw ArgumentError('Invalid check-in');
    }
    final key = habit.key(day, user);
    final previous = progress(habit).on(day);
    if (expectedLog != null &&
        (previous.revision != expectedLog.revision ||
            previous.count != expectedLog.count ||
            previous.skipped != expectedLog.skipped)) {
      throw const HabitLogConflict();
    }
    final increment =
        habit.together &&
        !correction &&
        !previous.skipped &&
        !log.skipped &&
        log.count == previous.count + 1;
    await _write(
      habit.shared,
      {
        'log:$key': {
          'key': key,
          ...log.toMap(),
          if (habit.together) 'actor': user,
          if (habit.shared) 'revision': previous.revision + 1,
        },
      },
      logHabitId: habit.id,
      expectedDefinition: definition,
      increment: increment ? habit : null,
    );
  }

  Future<bool> _putShared(String key, Map data, Habit? increment) async {
    for (var attempt = 0; ; attempt++) {
      try {
        await remote!.put(key, data).timeout(const Duration(seconds: 15));
        return true;
      } on HabitLogConflict {
        final shared = await _syncShared();
        // Only a relative +1 can safely be applied to the new total. Never
        // replay a stale correction, undo or skip over a partner's change.
        final row = shared?[key];
        if (increment == null || row == null || attempt >= 2) rethrow;
        final latest = logs[data['key']];
        final habit = habits[increment.id];
        if (habit == null || habit.snapshot != increment.snapshot) {
          throw const HabitLogConflict(habitChanged: true);
        }
        if (latest == null ||
            latest.skipped ||
            latest.revision < data['revision']) {
          rethrow;
        }
        // A dropped acknowledgement can leave this device retrying its own
        // committed +1. Only rebase over confirmed partner writes.
        if (row['actor'] == user &&
            latest.revision == data['revision'] &&
            latest.count == data['count']) {
          return false;
        }
        if (partner == null ||
            row['actor'] != partner ||
            (row['_writers']?[user] ?? -1) >= data['revision']) {
          rethrow;
        }
        if (latest.count >= habit.target) return false;
        data['count'] = latest.count + 1;
        data['revision'] = latest.revision + 1;
      }
    }
  }

  Future<void> _write(
    bool shared,
    Map<String, Map> entries, {
    bool request = false,
    Habit? increment,
    String? logHabitId,
    String? expectedDefinition,
  }) async {
    if (saving) throw StateError('Saving');
    saving = true;
    if (shared) _syncs[cache ?? this] = null;
    notifyListeners();
    try {
      if (shared && remote != null) {
        if (logHabitId != null) {
          final latest = await remote!
              .fetchHabit(logHabitId)
              .timeout(const Duration(seconds: 15));
          if (latest.snapshot != expectedDefinition) {
            await _syncShared();
            throw const HabitLogConflict(habitChanged: true);
          }
        } else if (expectedDefinition != null) {
          final latest = await _syncShared();
          final definition = latest?[entries.keys.first];
          if (definition == null ||
              Habit.fromMap(definition).snapshot != expectedDefinition) {
            throw const HabitEditConflict();
          }
        }
        final written = await _putShared(
          entries.keys.first,
          entries.values.first,
          increment,
        );
        if (!written) return; // The conflict refresh already loaded this total.
      }
      if (shared) _syncs[cache ?? this] = null;
      await cache?.putAll(entries);
      entries.forEach(_read);
      await reschedule(request: request);
    } on HabitLogConflict {
      rethrow;
    } on HabitEditConflict {
      rethrow;
    } catch (_) {
      if (shared) syncFailed = true;
      rethrow;
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  // Launch, resume and an open Habits screen share one native alarm queue.
  static Future<void> _pending = Future.value();

  Future<void> reschedule({bool request = false}) {
    if (notifications == null) return Future.value();
    return _pending = _pending.then((_) => _replaceReminders(request));
  }

  Future<void> _replaceReminders(bool request) async {
    try {
      final current = cache == null
          ? this
          : HabitRepository(user: user, cache: cache);
      final upcoming = reminderPlan(
        current.habits.values,
        current.reminders,
        current.logs,
        user,
        clock(),
      );
      reminderFailed = !await notifications!.replace(
        upcoming,
        request: request,
      );
    } catch (_) {
      reminderFailed = true;
    }
  }
}

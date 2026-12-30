import 'dart:async';
import 'dart:typed_data';
import 'habits_demo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:fourteen_november/theme/app_theme.dart';
import 'package:fourteen_november/features/habits/habits.dart';
import 'package:fourteen_november/features/habits/domain/habit.dart';
import 'package:fourteen_november/features/habits/data/habit_repository.dart';
import 'package:fourteen_november/features/habits/data/habit_notifications.dart';

class _FakeRemote implements HabitRemote {
  final rows = <String, Map>{};
  final logRows = <String, Map>{};
  bool offline = false;
  bool loseNextAcknowledgement = false;
  Future<void>? fetchDelay;
  Future<void> Function()? afterHabitRead;

  @override
  Future<Habit> fetchHabit(String id) async {
    if (offline) throw StateError('Offline');
    final habit = Habit.fromMap(rows['habit:$id']!);
    await afterHabitRead?.call();
    return habit;
  }

  @override
  Future<Map<String, Map>> fetch() async {
    if (offline) throw StateError('Offline');
    final result = {...rows};
    for (final id in logRows.keys.toList().reversed) {
      HabitRemote.mergeLog(result, id, logRows[id]!);
    }
    await fetchDelay;
    return result;
  }

  @override
  Future<void> put(String key, Map data) async {
    if (offline) throw StateError('Offline');
    if (key.startsWith('log:')) {
      final id = HabitRemote.logId(key, data['revision']);
      if (logRows.containsKey(id)) throw const HabitLogConflict();
      logRows[id] = {...data};
      if (loseNextAcknowledgement) {
        loseNextAcknowledgement = false;
        throw StateError('Lost acknowledgement');
      }
      return;
    }
    rows[key] = data;
  }
}

class _FakeNotifications implements HabitNotifications {
  final plans = <List<Map<String, Object>>>[];
  bool busy = false;

  @override
  Future<bool> replace(
    List<Map<String, Object>> plan, {
    required bool request,
  }) async {
    if (busy) throw StateError('Concurrent notification replacement');
    busy = true;
    await Future<void>.delayed(Duration.zero);
    plans.add(plan);
    busy = false;
    return true;
  }
}

void main() {
  final today = DateTime.utc(2026, 11, 14);
  Habit habit([Assignment assignment = Assignment.personal]) => Habit(
    id: 'tea',
    owner: 'alex',
    title: 'Tea',
    start: today,
    assignment: assignment,
  );
  test(
    'Sunday-based weekly quota counts dates, ignoring repeated check-ins',
    () {
      final h = habit()
        ..repeat = Repeat.quota
        ..quota = 2
        ..target = 3
        ..start = today.sunday;
      final logs = {h.key(today, 'alex'): const HabitLog(3)};
      final p = HabitProgress(h, 'alex', logs);
      expect(p.weekCount(today), 1);
      logs[h.key(today.plusDays(-1), 'alex')] = const HabitLog(3);
      expect(p.weekCount(today), 2);
      expect(p.weekCount(today.plusDays(-1)), 1);
      expect(p.reached(today.plusDays(-2)), false);
      expect(p.streak(today.plusDays(-1)).current, 0);
      expect(p.streak(today).current, 1);
      expect(p.streak(today.plusDays(1)).current, 1);
      expect(p.weekCount(today.plusDays(1)), 0);
    },
  );
  test('custom intervals respect start, end and selected calendar days', () {
    final h = habit()
      ..start = DateTime.utc(2026, 11, 16)
      ..repeat = Repeat.weeks
      ..weekdays = {1, 3, 5}
      ..end = DateTime.utc(2026, 11, 30);
    expect(h.due(h.start.plusDays(-1)), false);
    expect(h.due(h.start), true);
    expect(h.due(h.start.plusDays(1)), false);
    expect(h.due(h.start.plusDays(4)), true);
    expect(h.due(h.start.plusDays(7)), false);
    expect(h.due(h.end!), true);
    expect(h.due(h.end!.plusDays(2)), false);
    h.repeat = Repeat.days;
    expect(h.due(h.start.plusDays(6)), true);
    h.repeat = Repeat.weekdays;
    expect(h.due(h.start.plusDays(7)), true);
  });
  test(
    'two stale devices add together, reject stale edits and recover on refresh',
    () async {
      final remote = _FakeRemote();
      final h = habit(Assignment.together)..target = 8;
      final a = HabitRepository(
        user: 'alex',
        partner: 'sam',
        remote: remote,
        clock: () => today,
      );
      final b = HabitRepository(
        user: 'sam',
        partner: 'alex',
        remote: remote,
        clock: () => today,
      );
      await a.save(h, const HabitReminders());
      await b.refresh();
      await Future.wait([
        a.record(h, today, const HabitLog(1), expectedLog: const HabitLog()),
        b.record(h, today, const HabitLog(1), expectedLog: const HabitLog()),
      ]);
      await a.refresh();
      await b.refresh();
      expect(a.progress(h).on(today).count, 2);
      expect(b.progress(h).on(today).count, 2);
      final oldLog = b.progress(h).on(today);
      await a.record(h, today, const HabitLog(3));
      await expectLater(
        b.record(h, today, const HabitLog(1)),
        throwsA(isA<HabitLogConflict>()),
      );
      expect(b.progress(h).on(today).count, 3);
      await expectLater(
        b.record(h, today, const HabitLog(4), expectedLog: oldLog),
        throwsA(isA<HabitLogConflict>()),
      );
      expect(remote.logRows.length, 3);
      await b.record(h, today, const HabitLog(2));
      // Saving an absolute correction of 4 from a displayed 3 is not a +1.
      await expectLater(
        a.record(
          h,
          today,
          const HabitLog(4),
          expectedLog: a.progress(h).on(today),
          correction: true,
        ),
        throwsA(isA<HabitLogConflict>()),
      );
      await a.refresh();
      expect(a.progress(h).on(today).count, 2);
    },
  );
  for (final partnerAdded in [false, true]) {
    test(
      'a lost +1 is not counted twice (partner added: $partnerAdded)',
      () async {
        final remote = _FakeRemote()..loseNextAcknowledgement = true;
        final h = habit(Assignment.together)..target = 8;
        final a = HabitRepository(
          user: 'alex',
          partner: 'sam',
          remote: remote,
          clock: () => today,
        );
        await a.save(h, const HabitReminders());
        Future<void> increment() => a.record(h, today, const HabitLog(1));
        await expectLater(increment(), throwsStateError);
        expect(a.progress(h).on(today).count, 0);
        if (partnerAdded) {
          final b = HabitRepository(
            user: 'sam',
            partner: 'alex',
            remote: remote,
            clock: () => today,
          );
          await b.refresh();
          await b.record(h, today, const HabitLog(2));
          await expectLater(increment(), throwsA(isA<HabitLogConflict>()));
        } else {
          await increment();
        }
        final expected = partnerAdded ? 2 : 1;
        expect(a.progress(h).on(today).count, expected);
        expect(remote.logRows, hasLength(expected));
        expect(a.syncFailed, false);
      },
    );
  }
  test('simultaneous completion of a single shared goal counts once', () async {
    final remote = _FakeRemote();
    final h = habit(Assignment.together);
    final a = HabitRepository(
      user: 'alex',
      partner: 'sam',
      remote: remote,
      clock: () => today,
    );
    final b = HabitRepository(
      user: 'sam',
      partner: 'alex',
      remote: remote,
      clock: () => today,
    );
    await a.save(h, const HabitReminders());
    await b.refresh();
    await a.record(h, today, const HabitLog(1));
    await b.record(h, today, const HabitLog(1), expectedLog: const HabitLog());
    expect(remote.logRows.length, 1);
    expect(b.progress(h).on(today).count, 1);
    await b.record(h, today, const HabitLog());
    await a.refresh();
    expect(a.progress(h).on(today).count, 0);
  });
  test(
    'skip preserves a streak, missed days reset it, undo is reversible',
    () async {
      final r = sampleHabits();
      final h = r.habits['call']!;
      expect(r.progress(h).streak(today), (current: 7, best: 11));
      await r.record(h, today.plusDays(-8), const HabitLog(0, true));
      expect(r.progress(h).streak(today).current, 18);
      await r.record(h, today.plusDays(-8), const HabitLog());
      expect(r.progress(h).streak(today).current, 7);
      await expectLater(
        r.record(h, today.plusDays(1), const HabitLog(1)),
        throwsArgumentError,
      );
    },
  );
  test(
    'shared entries sync across devices and reminder settings stay local',
    () async {
      final remote = _FakeRemote();
      final a = HabitRepository(
        user: 'alex',
        partner: 'sam',
        remote: remote,
        clock: () => today,
      );
      final b = HabitRepository(
        user: 'sam',
        partner: 'alex',
        remote: remote,
        clock: () => today,
      );
      for (final mode in [Assignment.together, Assignment.each]) {
        final h = habit(mode)..title = 'چای';
        final testHabit = Habit.fromMap({...h.toMap(), 'id': mode.name});
        await a.save(testHabit, const HabitReminders([420]));
        await a.record(testHabit, today, const HabitLog(1));
        await b.refresh();
        expect(b.syncFailed, false);
        expect(b.alarm(testHabit).minutes, isEmpty);
        expect(b.habits[testHabit.id]!.title, 'چای');
        expect(b.progress(testHabit).done(today), mode == Assignment.together);
        expect(b.progress(testHabit, 'alex').done(today), true);
        await b.record(testHabit, today, const HabitLog());
        await a.refresh();
        expect(a.progress(testHabit).done(today), mode == Assignment.each);
      }
    },
  );
  test(
    'failed shared saves do not report success and personal writes stay offline',
    () async {
      final remote = _FakeRemote()..offline = true;
      final r = HabitRepository(
        user: 'alex',
        remote: remote,
        clock: () => today,
      );
      final h = habit();
      await expectLater(
        r.save(habit(Assignment.together), const HabitReminders()),
        throwsStateError,
      );
      expect(r.habits, isEmpty);
      await r.save(h, const HabitReminders());
      await r.record(h, today, const HabitLog(1));
      await r.refresh();
      expect(r.syncFailed, true);
      expect(r.progress(h).done(today), true);
      expect(remote.rows, isEmpty);
    },
  );
  test(
    'isolated Hive profiles and refresh reject shared collisions and invalid log owners',
    () async {
      final cache = await Hive.openBox('testhabits', bytes: Uint8List(0));
      addTearDown(cache.close);
      final remote = _FakeRemote();
      final a = HabitRepository(
        user: 'alex',
        partner: 'sam',
        cache: cache,
        remote: remote,
        clock: () => today,
      );
      final h = habit();
      await a.save(h, const HabitReminders([90], false));
      await a.record(h, today, const HabitLog(1));
      final definition = cache.get('habit:tea');
      await cache.delete('habit:tea');
      await cache.put('habit:tea', definition);
      final b = HabitRepository(
        user: 'sam',
        partner: 'alex',
        cache: cache,
        remote: remote,
        clock: () => today,
      );
      expect(b.habits, isEmpty);
      expect(b.logs, isEmpty);
      expect(b.reminders, isEmpty);
      remote.rows['habit:tea'] = habit(Assignment.together).toMap();
      await b.refresh();
      expect(b.syncFailed, true);
      remote.rows.clear();
      final key = h.key(today, 'alex');
      remote.rows['log:$key'] = {'key': key, 'count': 0, 'skipped': false};
      await b.refresh();
      expect(b.syncFailed, true);
      final restored = HabitRepository(user: 'alex', cache: cache);
      expect(restored.alarm(h).stopAtGoal, false);
      expect(restored.progress(h).done(today), true);
      remote.rows.clear();
      remote.rows['habit:book'] = {
        ...habit(Assignment.each).toMap(),
        'id': 'book',
      };
      const bad = 'book:2026-11-14:other';
      remote.rows['log:$bad'] = {'key': bad, 'count': 1, 'skipped': false};
      await a.refresh();
      expect(a.syncFailed, true);
      expect(a.logs[bad], isNull);
    },
  );
  test('bad remote calendar fields rejected, no unbounded reminder search', () {
    final h = habit()..repeat = Repeat.weeks;
    for (final change in [
      {
        'weekdays': [8],
      },
      {'interval': 10000},
      {'icon': -1},
      {'color': 999},
    ]) {
      expect(
        () => Habit.fromMap({...h.toMap(), ...change}),
        throwsFormatException,
      );
    }
    h.weekdays = {9};
    expect(
      reminderPlan(
        [h],
        {
          h.id: const HabitReminders([90]),
        },
        {},
        'alex',
        today,
      ),
      isEmpty,
    );
  });
  test(
    'offline reminder replenishment serializes app and screen plans',
    () async {
      final cache = await Hive.openBox('testalarms', bytes: Uint8List(0));
      addTearDown(cache.close);
      final notifications = _FakeNotifications();
      final remote = _FakeRemote()..offline = true;
      var now = today;
      HabitRepository current() => HabitRepository(
        user: 'alex',
        cache: cache,
        remote: remote,
        notifications: notifications,
        clock: () => now,
      );
      final screen = current();
      await screen.save(habit(), const HabitReminders([480]));
      now = today.plusDays(65);
      await screen.refresh();
      expect(screen.syncFailed, true);
      await Future.wait([current().reschedule(), screen.reschedule()]);
      expect(notifications.plans.length, 3);
      expect(notifications.plans.last.length, 60);
      expect(notifications.plans.last.first['day'], now.day);
      expect(notifications.plans.last.first['month'], now.month);
      expect(screen.reminderFailed, false);
    },
  );
  test(
    'an old screen cannot overwrite a newer Hive save or alarm plan',
    () async {
      final cache = await Hive.openBox('testrefresh', bytes: Uint8List(0));
      addTearDown(cache.close);
      final notifications = _FakeNotifications();
      final remote = _FakeRemote();
      HabitRepository screen() => HabitRepository(
        user: 'alex',
        partner: 'sam',
        cache: cache,
        remote: remote,
        notifications: notifications,
        clock: () => today,
      );
      final first = screen();
      final h = habit(Assignment.together);
      await first.save(h, const HabitReminders([480]));
      final gate = Completer<void>();
      remote.fetchDelay = gate.future;
      final delayed = first.refresh();
      remote.fetchDelay = null;
      final second = screen();
      final edited = Habit.fromMap(h.toMap())..title = 'Green tea';
      await second.save(edited, const HabitReminders([540]));
      final planCount = notifications.plans.length;
      gate.complete();
      await delayed;
      expect(screen().habits[h.id]!.title, 'Green tea');
      expect(notifications.plans, hasLength(planCount));
      await first.reschedule();
      expect(notifications.plans.last.first['title'], 'Green tea');
      expect(notifications.plans.last.first['hour'], 9);
    },
  );
  test(
    'personal check-ins and reminder edits preserve a pending partner refresh',
    () async {
      final cache = await Hive.openBox('testlocalwrites', bytes: Uint8List(0));
      addTearDown(cache.close);
      final remote = _FakeRemote();
      final notifications = _FakeNotifications();
      final screen = HabitRepository(
        user: 'alex',
        partner: 'sam',
        cache: cache,
        remote: remote,
        notifications: notifications,
        clock: () => today,
      );
      final partner = HabitRepository(
        user: 'sam',
        partner: 'alex',
        remote: remote,
        clock: () => today,
      );
      final shared = habit(Assignment.together);
      final personal = Habit(
        id: 'run',
        owner: 'alex',
        title: 'Run',
        start: today,
      );
      await screen.save(shared, const HabitReminders([480]));
      await screen.save(personal, const HabitReminders());
      await partner.refresh();
      await partner.record(shared, today, const HabitLog(1));

      final gate = Completer<void>();
      remote.fetchDelay = gate.future;
      final delayed = screen.refresh();
      await screen.record(personal, today, const HabitLog(1));
      await screen.save(shared, const HabitReminders([540]));
      expect(notifications.plans.last.first['day'], today.day);
      gate.complete();
      await delayed;

      expect(screen.progress(shared).on(today).count, 1);
      final cached = HabitRepository(user: 'alex', cache: cache);
      expect(cached.progress(shared).on(today).count, 1);
      expect(cached.progress(personal).on(today).count, 1);
      expect(cached.alarm(shared).minutes, [540]);
      expect(notifications.plans.last.first['day'], today.plusDays(1).day);
      expect(notifications.plans.last.first['hour'], 9);
    },
  );
  testWidgets('leaving Habits cancels an outstanding refresh', (t) async {
    final gate = Completer<void>();
    final remote = _FakeRemote()..fetchDelay = gate.future;
    remote.rows['habit:tea'] = habit(Assignment.together).toMap();
    final repo = HabitRepository(user: 'alex', remote: remote);
    await t.pumpWidget(MaterialApp(home: HabitsScreen(repository: repo)));
    expect(repo.syncing, true);
    await t.pumpWidget(const SizedBox());
    gate.complete();
    await t.pump();
    expect(repo.syncing, false);
    expect(repo.habits, isEmpty);
  });
  test('reminders follow local schedule, skip, goal and explicit opt out', () {
    final h = habit()..target = 2;
    final alarm = {
      h.id: const HabitReminders([480, 720, 840]),
    };
    final logs = <String, HabitLog>{};
    final now = DateTime(2026, 11, 14, 9);
    List<Map<String, Object>> plan() =>
        reminderPlan([h], alarm, logs, 'alex', now);
    expect(plan().length, 60);
    expect(plan().first['hour'], 12);
    logs[h.key(today, 'alex')] = const HabitLog(2);
    expect(plan().first['day'], 15);
    alarm[h.id] = const HabitReminders([480, 720, 840], false);
    expect(plan().first['day'], 14);
    logs[h.key(today, 'alex')] = const HabitLog(0, true);
    expect(plan().first['day'], 15);
    h.end = today;
    expect(plan(), isEmpty);
  });

  Future<void> show(
    WidgetTester t,
    HabitRepository repo, {
    bool light = false,
    double width = 402,
  }) async {
    t.view.physicalSize = Size(width, 874);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: light ? AppTheme.light : AppTheme.dark,
        home: HabitsScreen(repository: repo),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String text) async {
    final f = find.text(text);
    await t.ensureVisible(f);
    await t.tap(f);
    await t.pumpAndSettle();
  }

  group('shared habit edits', () {
    late _FakeRemote remote;
    late HabitRepository repo;
    late HabitRepository partner;

    setUp(() async {
      remote = _FakeRemote();
      HabitRepository device(String user, String other) => HabitRepository(
        user: user,
        partner: other,
        remote: remote,
        clock: () => today,
      );
      repo = device('alex', 'sam');
      partner = device('sam', 'alex');
      await repo.save(habit(Assignment.together), const HabitReminders());
      await partner.refresh();
    });

    Future<void> changeGoal() => partner.save(
      habit(Assignment.together)..target = 3,
      const HabitReminders(),
    );

    testWidgets('a lowered goal cannot turn Save progress into Undo', (
      t,
    ) async {
      await changeGoal();
      await partner.record(partner.habits['tea']!, today, const HabitLog(1));
      await repo.refresh();
      await show(t, repo);
      await tap(t, 'Tea');
      await t.drag(find.byType(ListView), const Offset(0, -300));
      await t.pumpAndSettle();
      await tap(t, '1 of 3 times');
      await t.tap(find.byTooltip('Increase'));
      await t.pumpAndSettle();
      await partner.save(habit(Assignment.together), const HabitReminders());
      await repo.refresh();
      await t.pumpAndSettle();
      await tap(t, 'Save progress');
      expect(find.textContaining('This habit changed.'), findsOneWidget);
      expect(remote.logRows, hasLength(1));
      expect(repo.progress(repo.habits['tea']!).on(today).count, 1);
    });

    for (final refreshed in [true, false]) {
      testWidgets('a tile rejects a rescheduled day (refreshed: $refreshed)', (
        t,
      ) async {
        await show(t, repo);
        await partner.save(
          habit(Assignment.together)..start = today.plusDays(1),
          const HabitReminders(),
        );
        if (refreshed) await repo.refresh();
        await t.tap(find.byTooltip('Complete Tea'));
        await t.pumpAndSettle();
        expect(find.textContaining('This habit changed.'), findsOneWidget);
        expect(repo.habits['tea']!.due(today), false);
        expect(remote.logRows, isEmpty);
        expect(repo.logs, isEmpty);
      });

      testWidgets('details reject a changed goal (refreshed: $refreshed)', (
        t,
      ) async {
        await show(t, repo);
        await tap(t, 'Tea');
        await changeGoal();
        if (refreshed) await repo.refresh();
        await t.tap(find.text('Done for both'));
        await t.pumpAndSettle();
        expect(find.textContaining('This habit changed.'), findsOneWidget);
        expect(repo.habits['tea']!.target, 3);
        expect(remote.logRows, isEmpty);
        expect(repo.logs, isEmpty);
        await tap(t, 'Add time');
        expect(repo.progress(repo.habits['tea']!).on(today).count, 1);
      });
    }

    test(
      'a collision cannot retry an increment on a rescheduled day',
      () async {
        await changeGoal();
        await repo.refresh();
        final h = repo.habits['tea']!;
        await partner.record(h, today, const HabitLog(1));
        remote.afterHabitRead = () => partner.save(
          Habit.fromMap(h.toMap())..start = today.plusDays(1),
          const HabitReminders(),
        );
        await expectLater(
          repo.record(h, today, const HabitLog(1)),
          throwsA(isA<HabitLogConflict>()),
        );
        expect(repo.habits['tea']!.due(today), false);
        expect(remote.logRows, hasLength(1));
        expect(repo.progress(h).on(today).count, 1);
      },
    );

    testWidgets('a reminder-only save preserves a refreshed goal offline', (
      t,
    ) async {
      await show(t, repo);
      await tap(t, 'Tea');
      await tap(t, 'Edit');
      await tap(t, 'Reminders');
      await t.tap(find.byType(Switch).first);
      await t.pumpAndSettle();
      await tap(t, 'Save reminders');
      await changeGoal();
      await repo.refresh();
      remote.offline = true;
      await tap(t, 'Save changes');
      expect(find.text('Habit details'), findsOneWidget);
      expect(repo.reminders['tea']!.minutes, [540]);
      expect(repo.habits['tea']!.target, 3);
      expect(remote.rows['habit:tea']!['target'], 3);
    });

    for (final refreshed in [true, false]) {
      testWidgets('stale edits require reopening (refreshed: $refreshed)', (
        t,
      ) async {
        await show(t, repo);
        await tap(t, 'Tea');
        await tap(t, 'Edit');
        await t.enterText(find.byType(TextFormField).first, 'Green tea');
        await changeGoal();
        if (refreshed) {
          await repo.refresh();
          remote.offline = true;
        }
        await tap(t, 'Save changes');
        expect(find.textContaining('This habit changed.'), findsOneWidget);
        expect(repo.habits['tea']!.target, 3);
        expect(remote.rows['habit:tea']!['target'], 3);
        expect(remote.rows['habit:tea']!['title'], 'Tea');
        expect(repo.syncFailed, false);
      });
    }
  });

  testWidgets('stale quick actions cannot overwrite refreshed progress', (
    t,
  ) async {
    final remote = _FakeRemote();
    final repo = HabitRepository(
      user: 'alex',
      partner: 'sam',
      remote: remote,
      clock: () => today,
    );
    final partner = HabitRepository(
      user: 'sam',
      partner: 'alex',
      remote: remote,
      clock: () => today,
    );
    final h = habit(Assignment.together)..target = 5;
    await partner.save(h, const HabitReminders());
    await partner.record(h, today, const HabitLog(1));
    await show(t, repo);

    // Tap the rendered button before Flutter paints the refreshed count.
    Future<void> staleTap(Finder button, int count) async {
      await partner.record(h, today, HabitLog(count));
      await repo.refresh();
      final writes = remote.logRows.length;
      await t.tap(button);
      await t.pumpAndSettle();
      expect(remote.logRows.length, writes);
      expect(repo.progress(h).on(today).count, count);
      expect(find.textContaining('Progress changed.'), findsOneWidget);
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    }

    await staleTap(find.byTooltip('Add Tea'), 3);
    await tap(t, 'Tea');
    await staleTap(find.text('Add time'), 5);
    await staleTap(find.text('Undo'), 2);
    await staleTap(find.text('Skip today'), 4);
  });
  testWidgets('a prior weekly goal counts without undoing an earlier day', (
    t,
  ) async {
    final repo = sampleHabits(empty: true);
    final h = habit()
      ..repeat = Repeat.quota
      ..quota = 1
      ..start = today.sunday;
    await repo.save(h, const HabitReminders());
    await repo.record(h, today.plusDays(-1), const HabitLog(1));
    await show(t, repo);
    expect(find.text('1 of 1 done'), findsOneWidget);
    expect(find.text('Weekly goal met'), findsOneWidget);
    await t.tap(find.byTooltip('Complete Tea'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Undo Tea'));
    await t.pumpAndSettle();
    expect(repo.progress(h).done(today), false);
    expect(repo.progress(h).done(today.plusDays(-1)), true);
    expect(find.text('1 of 1 done'), findsOneWidget);
    await tap(t, '12');
    expect(find.text('0 of 1 done'), findsOneWidget);
  });
  testWidgets(
    'empty state, personal form, weekly schedule and reminder settings',
    (t) async {
      final r = sampleHabits(empty: true);
      await show(t, r);
      await tap(t, 'Create a habit');
      await t.enterText(find.byType(TextFormField).first, 'Drink tea');
      await t.pumpAndSettle();
      await tap(t, 'Repeat');
      await tap(t, 'Weekly');
      await tap(t, 'Save schedule');
      await tap(t, 'Reminders');
      await t.tap(find.byType(Switch).first);
      await t.pumpAndSettle();
      await tap(t, 'Save reminders');
      await tap(t, 'Create habit');
      expect(find.text('Drink tea'), findsOneWidget);
      expect(r.habits.values.single.repeat, Repeat.quota);
      expect(r.reminders.values.single.minutes, [540]);
    },
  );
  testWidgets('filters, check and undo, history, shared and personal counts', (
    t,
  ) async {
    final r = sampleHabits();
    await show(t, r);
    expect(find.text('2 of 4 done'), findsOneWidget);
    await t.tap(find.byTooltip('Add Drink water'));
    await t.pumpAndSettle();
    expect(find.text('6 of 8 glasses'), findsOneWidget);
    await tap(t, 'Ours');
    expect(find.text('Partner'), findsOneWidget);
    await t.tap(find.byTooltip('Complete Goodnight call'));
    await t.pumpAndSettle();
    expect(find.text('2 of 2 done'), findsOneWidget);
    await tap(t, 'Goodnight call');
    await tap(t, 'Undo');
    expect(find.text('7 days'), findsOneWidget);
    await tap(t, '6');
    await tap(t, 'Mark done');
    expect(find.text('19 days'), findsNWidgets(2));
  });
  testWidgets(
    'compact light layout supports both check-in choices and custom repeats',
    (t) async {
      final r = sampleHabits();
      await show(t, r, light: true, width: 340);
      await t.tap(find.byTooltip('New habit'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).first, 'پیاده‌روی');
      await tap(t, 'Both of us');
      await tap(t, 'Check-in');
      await tap(t, 'One each');
      await tap(t, 'Save');
      await tap(t, 'Repeat');
      await tap(t, 'Custom');
      await tap(t, 'Save schedule');
      await tap(t, 'Create habit');
      await tap(t, 'Share habit');
      expect(r.habits.values.last.assignment, Assignment.each);
      expect(r.habits.values.last.repeat, Repeat.weeks);
    },
  );
}

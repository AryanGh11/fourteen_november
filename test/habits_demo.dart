import 'package:flutter/material.dart';
import 'package:fourteen_november/theme/app_theme.dart';
import 'package:fourteen_november/features/habits/habits.dart';
import 'package:fourteen_november/features/habits/domain/habit.dart';
import 'package:fourteen_november/features/habits/data/habit_repository.dart';

// Memory only. This entry point never starts AppInitializer, Hive, Appwrite
// or native reminder scheduling.
HabitRepository sampleHabits({bool empty = false}) {
  final today = DateTime.utc(2026, 11, 14);
  final repo = HabitRepository(
    user: 'alex',
    partner: 'sam',
    clock: () => today,
  );
  if (empty) return repo;
  final water = Habit(
    id: 'water',
    owner: 'alex',
    title: 'Drink water',
    description: 'One glass at a time',
    icon: 0,
    color: 6,
    target: 8,
    unit: 'Glass',
    start: today.plusDays(-20),
  );
  final call = Habit(
    id: 'call',
    owner: 'alex',
    title: 'Goodnight call',
    description: 'قبل خواب صداتو بشنوم',
    icon: 1,
    color: 1,
    assignment: Assignment.together,
    start: today.plusDays(-19),
  );
  final book = Habit(
    id: 'book',
    owner: 'sam',
    title: 'Read 10 pages',
    icon: 2,
    color: 5,
    assignment: Assignment.each,
    start: today.plusDays(-8),
  );
  final walk = Habit(
    id: 'walk',
    owner: 'alex',
    title: 'Evening walk',
    icon: 3,
    color: 2,
    repeat: Repeat.quota,
    start: today.plusDays(-7),
  );
  for (final h in [water, call, book, walk]) {
    repo.habits[h.id] = h;
  }
  repo.reminders.addAll({
    'water': const HabitReminders([540, 810, 1080]),
    'call': const HabitReminders([1350]),
    'book': const HabitReminders([495]),
  });
  for (var i = 1; i <= 19; i++) {
    final d = today.plusDays(-i);
    if (i != 8) repo.logs[call.key(d, repo.user)] = const HabitLog(1);
    repo.logs[water.key(d, repo.user)] = const HabitLog(8);
    if (i <= 8 && i != 2 && i != 4) {
      repo.logs[book.key(d, repo.user)] = const HabitLog(1);
    }
  }
  repo.logs[water.key(today, repo.user)] = const HabitLog(5);
  repo.logs[book.key(today, repo.user)] = const HabitLog(1);
  repo.logs[walk.key(today, repo.user)] = const HabitLog(1);
  repo.logs[walk.key(today.plusDays(-3), repo.user)] = const HabitLog(1);
  return repo;
}

void main() {
  final query = Uri.base.queryParameters;
  final empty = const bool.fromEnvironment('EMPTY') || query['empty'] == 'true';
  final light = const bool.fromEnvironment('LIGHT') || query['light'] == 'true';
  var preview = empty
      ? 2
      : light
      ? 1
      : 0;
  runApp(
    StatefulBuilder(
      builder: (context, update) {
        final repo = sampleHabits(empty: preview == 2);
        return MaterialApp(
          key: ValueKey(preview),
          theme: preview == 1 ? AppTheme.light : AppTheme.dark,
          debugShowCheckedModeBanner: false,
          home: Builder(
            builder: (c) => Stack(
              children: [
                HabitsScreen(repository: repo),
                // Hold the Habits heading to cycle dark, light and first visit.
                Positioned(
                  top: MediaQuery.paddingOf(c).top,
                  left: MediaQuery.sizeOf(c).width / 2 - 60,
                  width: 120,
                  height: 56,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: () =>
                        update(() => preview = (preview + 1) % 3),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

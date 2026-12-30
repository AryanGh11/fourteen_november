import 'package:flutter_test/flutter_test.dart';
import 'package:fourteen_november/features/habits/domain/habit.dart';
import 'package:fourteen_november/features/habits/data/habit_repository.dart';

void main() {
  test('shared habits use the row ID and native weekday arrays', () {
    final habit = Habit(
      id: 'h',
      owner: 'u',
      start: DateTime.utc(2026, 12, 31),
      assignment: Assignment.each,
      title: 'ورزش',
      repeat: Repeat.weekdays,
      weekdays: {1, 3},
    );
    final columns = HabitRemote.habitColumns(habit.toMap());
    expect(columns.containsKey('id'), isFalse);
    expect(columns.containsKey('payload'), isFalse);
    expect(columns['weekdays'], [1, 3]);
    expect(columns.containsKey('end'), isTrue);
    expect(HabitRemote.habitFromRow('h', columns).snapshot, habit.snapshot);
  });

  for (final together in [true, false]) {
    test(
      'check-in columns preserve revision and actor (together=$together)',
      () {
        final log = {
          'key': "h:2026-12-31:${together ? '*' : 'u'}",
          if (together) 'actor': 'u',
          'revision': 3,
          'count': 2,
          'skipped': false,
        };
        final columns = HabitRemote.logColumns(log);
        expect(columns['habitId'], 'h');
        expect(columns['date'], '2026-12-31');
        expect(columns['userId'], together ? null : 'u');
        expect(columns['actorId'], 'u');
        expect(HabitRemote.logFromRow(columns), log);
      },
    );
  }
}

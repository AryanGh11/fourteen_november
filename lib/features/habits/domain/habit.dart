// Store local calendar dates as UTC midnights. Date arithmetic then counts
// calendar days even across DST and never shifts a check-in to another day.
DateTime habitDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

extension HabitDay on DateTime {
  DateTime plusDays(int days) => DateTime.utc(year, month, day + days);
  DateTime get sunday => plusDays(-(weekday % 7));
  String get dateKey => toIso8601String().substring(0, 10);
}

enum Assignment { personal, together, each }

enum Repeat { daily, quota, weekdays, days, weeks }

class Habit {
  final String id;
  final String owner;
  String title;
  String description;
  int icon;
  int color;
  Assignment assignment;
  int target;
  String unit;
  DateTime start;
  DateTime? end;
  Repeat repeat;
  int interval;
  Set<int> weekdays;
  int quota;

  Habit({
    required this.id,
    required this.owner,
    required this.start,
    this.title = '',
    this.description = '',
    this.icon = 4,
    this.color = 0,
    this.assignment = Assignment.personal,
    this.target = 1,
    this.unit = 'Time',
    this.end,
    this.repeat = Repeat.daily,
    this.interval = 2,
    Set<int>? weekdays,
    this.quota = 3,
  }) : weekdays = weekdays ?? {start.weekday};

  bool get shared => assignment != Assignment.personal;
  bool get together => assignment == Assignment.together;
  String get plural => switch (unit) {
    'Glass' => 'glasses',
    'Entry' => 'entries',
    _ => '${unit.toLowerCase()}s',
  };
  String get amount =>
      target == 1 ? '1 ${unit.toLowerCase()}' : '$target $plural';

  bool due(DateTime day) {
    if (day.isBefore(start) || (end != null && day.isAfter(end!))) return false;
    return switch (repeat) {
      Repeat.daily || Repeat.quota => true,
      Repeat.weekdays => weekdays.contains(day.weekday),
      Repeat.days => day.difference(start).inDays % interval == 0,
      Repeat.weeks =>
        weekdays.contains(day.weekday) &&
            day.sunday.difference(start.sunday).inDays % (interval * 7) == 0,
    };
  }

  String key(DateTime day, String user) =>
      '$id:${day.dateKey}:${together ? "*" : user}';

  Map<String, dynamic> toMap() => {
    'id': id,
    'owner': owner,
    'title': title,
    'description': description,
    'icon': icon,
    'color': color,
    'assignment': assignment.name,
    'unit': unit,
    'target': target,
    'start': start.dateKey,
    'end': end?.dateKey,
    'repeat': repeat.name,
    'interval': interval,
    'weekdays': weekdays.toList(),
    'quota': quota,
  };

  factory Habit.fromMap(Map data) {
    final habit = Habit(
      id: data['id'],
      owner: data['owner'],
      title: data['title'],
      description: data['description'],
      icon: data['icon'],
      color: data['color'],
      assignment: Assignment.values.byName(data['assignment']),
      target: data['target'],
      unit: data['unit'],
      start: habitDay(DateTime.parse(data['start'])),
      end: data['end'] == null ? null : habitDay(DateTime.parse(data['end'])),
      repeat: Repeat.values.byName(data['repeat']),
      interval: data['interval'],
      weekdays: Set<int>.from(data['weekdays']),
      quota: data['quota'],
    );
    if (habit.interval < 1 ||
        habit.interval > 52 ||
        habit.icon < 0 ||
        habit.icon >= 12 ||
        habit.color < 0 ||
        habit.color >= 8 ||
        habit.target > 999 ||
        habit.unit.trim().isEmpty ||
        habit.weekdays.any((day) => day < 1 || day > 7) ||
        habit.target < 1 ||
        habit.quota < 1 ||
        habit.quota > 7 ||
        habit.title.trim().isEmpty ||
        habit.weekdays.isEmpty ||
        habit.start.year < 1900 ||
        habit.start.year > 2200 ||
        (habit.end != null &&
            (habit.end!.year > 2200 || habit.end!.isBefore(habit.start)))) {
      throw const FormatException('Invalid habit');
    }
    return habit;
  }
}

class HabitLog {
  final int count;
  final bool skipped;
  final int revision;
  const HabitLog([this.count = 0, this.skipped = false, this.revision = 0]);

  Map<String, dynamic> toMap() => {'count': count, 'skipped': skipped};
  HabitLog.fromMap(Map data)
    : count = data['count'],
      skipped = data['skipped'],
      revision = data['revision'] ?? 0;
}

class HabitReminders {
  final List<int> minutes;
  final bool stopAtGoal;
  const HabitReminders([this.minutes = const [], this.stopAtGoal = true]);
  HabitReminders.fromMap(Map data)
    : minutes = List<int>.from(data['minutes']),
      stopAtGoal = data['stopAtGoal'] ?? true;
  Map<String, dynamic> toMap() => {
    'minutes': minutes,
    'stopAtGoal': stopAtGoal,
  };
}

class HabitProgress {
  final Habit habit;
  final String user;
  final Map<String, HabitLog> logs;

  HabitProgress(this.habit, this.user, this.logs);

  HabitLog on(DateTime day) {
    final entry = logs[habit.key(day, user)] ?? const HabitLog();
    // An edited goal can be lower than a saved count. Undo should still
    // decrement from the visible goal without losing historical data.
    return entry.count > habit.target
        ? HabitLog(habit.target, entry.skipped, entry.revision)
        : entry;
  }

  bool done(DateTime day) => !on(day).skipped && on(day).count >= habit.target;

  int weekCount(DateTime day) {
    final sunday = day.sunday;
    var count = 0;
    for (var i = 0; i <= day.weekday % 7; i++) {
      final d = sunday.plusDays(i);
      if (habit.due(d) && done(d)) count++;
    }
    return count;
  }

  bool reached(DateTime day) =>
      done(day) ||
      habit.repeat == Repeat.quota && weekCount(day) >= habit.quota;

  ({int current, int best}) streak(DateTime today) {
    final weeks = habit.repeat == Repeat.quota;
    final limit = habit.end?.isBefore(today) == true ? habit.end! : today;
    var current = 0, best = 0;
    for (
      var d = habit.start;
      !d.isAfter(limit);
      d = weeks ? d.sunday.plusDays(7) : d.plusDays(1)
    ) {
      if (!habit.due(d)) continue;
      final weekEnd = d.sunday.plusDays(6);
      if (weeks
          ? weekCount(weekEnd.isAfter(limit) ? limit : weekEnd) >= habit.quota
          : done(d)) {
        current++;
        if (current > best) best = current;
      } else if (weeks
          ? d.sunday.isBefore(today.sunday)
          : d.isBefore(today) && !on(d).skipped) {
        current = 0;
      }
    }
    return (current: current, best: best);
  }
}

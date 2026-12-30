import 'package:flutter/services.dart';
import 'package:fourteen_november/features/habits/domain/habit.dart';

// iOS limits pending notifications across the whole app. Replenish the next
// 60 on launch, resume, sync and each local change. Send local wall times.
List<Map<String, Object>> reminderPlan(
  Iterable<Habit> habits,
  Map<String, HabitReminders> settings,
  Map<String, HabitLog> logs,
  String user,
  DateTime now,
) {
  final plan = <Map<String, Object>>[];
  final today = habitDay(now);
  for (final h in habits) {
    final alarm = settings[h.id];
    if (alarm == null || alarm.minutes.isEmpty) continue;
    final progress = HabitProgress(h, user, logs);
    var added = 0;
    final start = h.start.isAfter(today) ? h.start : today;
    final limit = start.plusDays(52 * 7 * 61);

    for (var d = start; added < 60 && d.isBefore(limit); d = d.plusDays(1)) {
      if (h.end != null && d.isAfter(h.end!)) break;
      if (!h.due(d) ||
          progress.on(d).skipped ||
          (alarm.stopAtGoal && progress.reached(d))) {
        continue;
      }
      for (final minutes in alarm.minutes) {
        if (d == today && minutes <= now.hour * 60 + now.minute) continue;
        plan.add({
          'title': h.title,
          'year': d.year,
          'month': d.month,
          'day': d.day,
          'hour': minutes ~/ 60,
          'minute': minutes % 60,
          'order': d.millisecondsSinceEpoch + minutes * 60000,
        });
        added++;
      }
    }
  }
  plan.sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));
  return plan.take(60).toList();
}

class HabitNotifications {
  static const _channel = MethodChannel('fourteen_november/habit_reminders');

  Future<bool> replace(
    List<Map<String, Object>> plan, {
    required bool request,
  }) async =>
      await _channel.invokeMethod<bool>('replace', {
        'items': plan,
        'request': request,
      }) ??
      false;
}

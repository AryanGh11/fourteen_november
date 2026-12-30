part of '../habits_screen.dart';

String _time(int minutes) => DateFormat(
  'h:mm a',
).format(DateTime.utc(2000, 1, 1, minutes ~/ 60, minutes % 60));
String _alarmLabel(HabitReminders alarm) => switch (alarm.minutes.length) {
  0 => 'Off',
  1 => _time(alarm.minutes.first),
  _ => '${alarm.minutes.length} times a day',
};

class _ReminderForm extends StatefulWidget {
  final Habit habit;
  final HabitReminders settings;
  const _ReminderForm(this.habit, this.settings);
  @override
  State<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<_ReminderForm> {
  late final times = [...widget.settings.minutes];
  late bool enabled = times.isNotEmpty;
  late bool stop = widget.settings.stopAtGoal;

  Future<void> _pick([int? current]) async {
    final initial = current ?? 540;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60),
    );
    if (!mounted || picked == null) return;
    final minutes = picked.hour * 60 + picked.minute;
    if (times.contains(minutes)) return;
    setState(() {
      times
        ..remove(current)
        ..add(minutes)
        ..sort();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    return Scaffold(
      appBar: _bar(c, 'Reminders'),
      body: _page([
        _summary(
          c,
          widget.habit,
          '${_repeatLabel(widget.habit)}  ·  ${widget.habit.amount}',
        ),
        const SizedBox(height: 20),
        _panel(
          _row(
            c,
            LucideIcons.bell,
            'Remind me',
            height: 62,
            control: Switch(
              value: enabled,
              onChanged: (v) => setState(() {
                enabled = v;
                if (v && times.isEmpty) times.add(540);
              }),
            ),
          ),
        ),
        if (enabled) ...[
          _heading('Reminder times'),
          _panel(
            Column(
              children: [
                for (final time in times) ...[
                  ListTile(
                    leading: Icon(LucideIcons.clock3, color: c.muted, size: 20),
                    title: _text(_time(time), 17, weight: _medium),
                    onTap: () => _pick(time),
                    trailing: IconButton(
                      tooltip: 'Remove time',
                      icon: const Icon(LucideIcons.circleMinus, size: 20),
                      color: c.dark ? AppColors.accent : Colors.pink,
                      onPressed: () => setState(() {
                        times.remove(time);
                        if (times.isEmpty) enabled = false;
                      }),
                    ),
                  ),
                  _separator(c),
                ],
                if (times.length < 12)
                  ListTile(
                    leading: Icon(LucideIcons.plus, color: c.accent, size: 20),
                    title: _text(
                      'Add a time',
                      16,
                      weight: _medium,
                      color: c.accent,
                    ),
                    onTap: _pick,
                  ),
              ],
            ),
          ),
          _gap,
          _panel(
            _row(
              c,
              LucideIcons.bellOff,
              'Stop when I reach my goal',
              height: 62,
              control: Switch(
                value: stop,
                onChanged: (v) => setState(() => stop = v),
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 18, 6, 0),
          child: _text(
            'Reminders follow your local time and only go to your phone, even for shared habits.',
            14,
            color: c.muted,
          ),
        ),
      ]),
      bottomNavigationBar: _footer(
        _button(
          'Save reminders',
          () => Navigator.pop(c, HabitReminders(enabled ? times : [], stop)),
        ),
      ),
    );
  }
}

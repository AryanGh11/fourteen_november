part of '../habits_screen.dart';

String _repeatLabel(Habit h) => switch (h.repeat) {
  Repeat.daily => 'Daily',
  Repeat.quota => '${h.quota} ${h.quota == 1 ? 'day' : 'days'} a week',
  Repeat.weekdays => [
    for (var i = 0; i < 7; i++)
      if (h.weekdays.contains(i == 0 ? 7 : i)) _days[i],
  ].join(', '),
  Repeat.days => h.interval == 1 ? 'Daily' : 'Every ${h.interval} days',
  Repeat.weeks => switch (h.interval) {
    1 => 'Every week',
    2 => 'Every other week',
    _ => 'Every ${h.interval} weeks',
  },
};

List<DateTime> _nextDates(Habit h, DateTime from, int limit) {
  final dates = <DateTime>[];
  final start = from.isBefore(h.start) ? h.start : from;
  for (var i = 0; i < 7 * 53 * (limit + 1) && dates.length < limit; i++) {
    final d = start.plusDays(i);
    if (h.end != null && d.isAfter(h.end!)) break;
    if (h.due(d)) dates.add(d);
  }
  return dates;
}

class _Schedule extends StatefulWidget {
  final Habit habit;
  const _Schedule(this.habit);
  @override
  State<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<_Schedule> {
  late final h = widget.habit;
  late var repeat = h.repeat;
  late var interval = h.interval;
  late var quota = h.quota;
  late var weekdays = {...h.weekdays};
  late var start = h.start;

  @override
  Widget build(BuildContext context) {
    final c = context;
    final preview = Habit(
      id: h.id,
      owner: h.owner,
      start: start,
      end: h.end,
      repeat: repeat,
      interval: interval,
      weekdays: weekdays,
      quota: quota,
    );
    final weekly = repeat == Repeat.quota || repeat == Repeat.weekdays;
    final custom = repeat == Repeat.days || repeat == Repeat.weeks;
    final dates = _nextDates(preview, start, 3);
    return Scaffold(
      appBar: _bar(c, 'Repeat'),
      body: _page([
        _summary(
          c,
          h,
          '${h.shared ? 'Both of us' : 'Just me'}  ·  ${h.amount} ${h.assignment == Assignment.each ? 'each' : 'per day'}',
        ),
        const SizedBox(height: 18),
        _segments(
          c,
          ['Daily', 'Weekly', 'Custom'],
          weekly
              ? 1
              : custom
              ? 2
              : 0,
          (i) => setState(
            () => repeat = [Repeat.daily, Repeat.quota, Repeat.weeks][i],
          ),
        ),
        if (weekly) ...[
          _heading('Which days?'),
          _choice(
            c,
            'Any days',
            'Choose how many days each week.',
            repeat == Repeat.quota,
            () => setState(() => repeat = Repeat.quota),
          ),
          const SizedBox(height: 11),
          _choice(
            c,
            'Specific days',
            'Pick the same days every week.',
            repeat == Repeat.weekdays,
            () => setState(() => repeat = Repeat.weekdays),
          ),
          const SizedBox(height: 18),
          if (repeat == Repeat.quota)
            _panel(
              Row(
                children: [
                  Expanded(child: _text('Days per week', 16, weight: _medium)),
                  _step(c, quota, (n) => setState(() => quota = n), max: 7),
                ],
              ),
              padding: 14,
            ),
        ],
        if (custom) ...[
          _heading('Repeat every'),
          _panel(
            Row(
              children: [
                _step(
                  c,
                  interval,
                  (n) => setState(() => interval = n),
                  max: 52,
                ),
                const Spacer(),
                DropdownButtonHideUnderline(
                  child: DropdownButton<Repeat>(
                    value: repeat,
                    style: _style(16, _medium, c.accent),
                    items: const [
                      DropdownMenuItem(value: Repeat.days, child: Text('Days')),
                      DropdownMenuItem(
                        value: Repeat.weeks,
                        child: Text('Weeks'),
                      ),
                    ],
                    onChanged: (r) => setState(() => repeat = r!),
                  ),
                ),
              ],
            ),
            padding: 12,
          ),
        ],
        if (repeat == Repeat.weekdays || repeat == Repeat.weeks) ...[
          _heading('On these days'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final index in [7, 1, 2, 3, 4, 5, 6])
                Flexible(
                  child: InkWell(
                    onTap: () => setState(() {
                      if (!weekdays.add(index) && weekdays.length > 1) {
                        weekdays.remove(index);
                      }
                    }),
                    child: Semantics(
                      selected: weekdays.contains(index),
                      label: _days[index % 7],
                      child: CircleAvatar(
                        radius: 22,
                        backgroundColor: weekdays.contains(index)
                            ? AppColors.primary
                            : c.card,
                        child: _text(
                          _days[index % 7][0],
                          16,
                          weight: _medium,
                          color: weekdays.contains(index) ? _purple : c.ink,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (custom) ...[
          const SizedBox(height: 20),
          _panel(
            _row(
              c,
              LucideIcons.calendarDays,
              'Starts',
              value: DateFormat('EEE, MMM d').format(start),
              tap: () async {
                final date = await _pickDate(c, start);
                if (mounted && date != null) setState(() => start = date);
              },
            ),
          ),
        ],
        const SizedBox(height: 26),
        _panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(LucideIcons.calendarDays, color: c.accent, size: 20),
                  _space,
                  Expanded(
                    child: _text(
                      _repeatLabel(preview),
                      17,
                      weight: _bold,
                      color: c.accent,
                    ),
                  ),
                ],
              ),
              _gap,
              if (dates.isEmpty)
                _text('No dates in this range. Check the end date.', 15)
              else if (repeat == Repeat.quota) ...[
                _text(
                  'Choose any $quota ${quota == 1 ? 'day' : 'days'} from Sunday to Saturday.',
                  15,
                ),
                const SizedBox(height: 6),
                _text(
                  'Two check-ins in a day still count as one day.',
                  14,
                  color: c.muted,
                ),
              ] else ...[
                if (repeat == Repeat.weeks || repeat == Repeat.weekdays)
                  _text(
                    [
                      for (final i in [7, 1, 2, 3, 4, 5, 6])
                        if (weekdays.contains(i))
                          DateFormat.EEEE().format(DateTime.utc(2024, 1, i)),
                    ].join(', '),
                    15,
                  ),
                const SizedBox(height: 6),
                _text(
                  'Next dates  ·  ${dates.map(DateFormat.MMMd().format).join(', ')}',
                  14,
                  color: c.muted,
                ),
              ],
            ],
          ),
          padding: 17,
        ),
      ]),
      bottomNavigationBar: _footer(
        _button(
          'Save schedule',
          dates.isEmpty
              ? null
              : () {
                  h
                    ..repeat = repeat
                    ..interval = interval
                    ..weekdays = weekdays
                    ..quota = quota
                    ..start = start;
                  Navigator.pop(c, h);
                },
        ),
      ),
    );
  }
}

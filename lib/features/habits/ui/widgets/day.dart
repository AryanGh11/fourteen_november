part of '../habits_screen.dart';

Widget _sky(BuildContext c, {bool intro = false, Widget? child}) {
  final light = !c.dark && !intro;
  return Container(
    constraints: BoxConstraints(minHeight: intro ? 231 : 132),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: intro
            ? const [Color(0xFF271F3B), Color(0xFF50386F), Color(0xFF825579)]
            : light
            ? const [Color(0xFFE5DDFE), Color(0xFFCEBCF4), Color(0xFFFFCCDC)]
            : const [Color(0xFF342754), Color(0xFF534080), Color(0xFF935F94)],
      ),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: SvgPicture.asset(
            'assets/habits/${intro
                ? 'night'
                : light
                ? 'day'
                : 'sky'}.svg',
            fit: BoxFit.fill,
          ),
        ),
        Positioned.fill(
          bottom: intro ? 32 : 9,
          child: Align(
            alignment: intro ? Alignment.bottomCenter : Alignment.bottomRight,
            child: Padding(
              padding: EdgeInsets.only(right: intro ? 0 : 12),
              child: FractionallySizedBox(
                widthFactor: intro ? .39 : .4,
                child: SvgPicture.asset('assets/habits/couple.svg', height: 96),
              ),
            ),
          ),
        ),
        child ?? const SizedBox(height: 231, width: double.infinity),
      ],
    ),
  );
}

List<Widget> _intro(BuildContext c, void Function(int) add) => [
  const SizedBox(height: 20),
  _sky(c, intro: true),
  const SizedBox(height: 27),
  _text('Our first habit', 27, weight: _bold, center: true),
  const SizedBox(height: 8),
  _text(
    'از کجا شروع کنیم، عشق من؟',
    17,
    color: c.dark ? const Color(0xFFD9C5FA) : c.accent,
    center: true,
  ),
  const SizedBox(height: 26),
  _text(
    'Pick a small habit for yourself or choose\nsomething you’d like to do together.',
    16,
    color: c.muted,
    center: true,
  ),
  const SizedBox(height: 38),
  Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < 3; i++)
        Expanded(
          child: InkWell(
            onTap: () => add(i),
            child: Column(
              children: [
                _badge(
                  c,
                  Habit(
                    id: '',
                    owner: '',
                    start: DateTime.utc(2000),
                    icon: i,
                    color: [6, 1, 5][i],
                  ),
                  size: 52,
                ),
                const SizedBox(height: 9),
                _text(
                  ['Drink water', 'Call at night', 'Read a book'][i],
                  14,
                  weight: _medium,
                  center: true,
                ),
              ],
            ),
          ),
        ),
    ],
  ),
];

class _Week extends StatelessWidget {
  final HabitRepository repo;
  final DateTime day;
  final ValueChanged<DateTime> select;
  const _Week(this.repo, this.day, this.select);

  @override
  Widget build(BuildContext context) => GestureDetector(
    onHorizontalDragEnd: (details) =>
        select(day.plusDays((details.primaryVelocity ?? 0) < 0 ? 7 : -7)),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 7; i++)
          Flexible(child: _cell(context, day.sunday.plusDays(i))),
      ],
    ),
  );

  Widget _cell(BuildContext c, DateTime d) {
    final selected = d == day;
    final scheduled = repo.habits.values.where((h) => h.due(d));
    final complete =
        scheduled.isNotEmpty &&
        scheduled.every((h) => repo.progress(h).reached(d));
    return InkWell(
      onTap: () => select(d),
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : null,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          children: [
            _text(
              _days[d.weekday % 7],
              12,
              weight: selected ? _bold : FontWeight.w400,
              color: selected ? _purple : c.muted,
            ),
            const SizedBox(height: 5),
            _text(
              '${d.day}',
              17,
              weight: selected ? _bold : _medium,
              color: selected ? _purple : c.ink,
            ),
            const SizedBox(height: 5),
            CircleAvatar(
              radius: 2.25,
              backgroundColor: selected
                  ? _purple
                  : d.isAfter(repo.today) || scheduled.isEmpty
                  ? Colors.transparent
                  : complete
                  ? AppColors.secondary
                  : c.accent,
            ),
          ],
        ),
      ),
    );
  }
}

class _Today extends StatelessWidget {
  final HabitRepository repo;
  final DateTime day;
  final int filter;
  final ValueChanged<int> onFilter;
  const _Today({
    required this.repo,
    required this.day,
    required this.filter,
    required this.onFilter,
  });

  @override
  Widget build(BuildContext context) {
    final visible = repo.habits.values.where(
      (h) => filter == 0 || h.shared == (filter == 2),
    );
    final scheduled = visible.where((h) => h.due(day)).toList();
    final count = scheduled.length;
    final done = scheduled.where((h) => repo.progress(h).reached(day)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sky(
          context,
          child: FractionallySizedBox(
            widthFactor: .57,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(19, 21, 0, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      DateFormat('EEEE, MMM d').format(day).toUpperCase(),
                      style: _style(
                        11,
                        _bold,
                        context.dark
                            ? const Color(0xFFDFD3FF)
                            : const Color(0xFF624B88),
                      ).copyWith(letterSpacing: 1.25),
                    ),
                  ),
                  const SizedBox(height: 7),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _text(
                      '$done of $count done',
                      30,
                      weight: _bold,
                      color: context.dark ? Colors.white : _purple,
                    ),
                  ),
                  _gap,
                  SizedBox(
                    width: 168,
                    child: _meter(
                      done,
                      count,
                      context.dark ? const Color(0xFFCEB8FF) : context.accent,
                      8,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _text(
                day == repo.today ? 'Today' : DateFormat.MMMd().format(day),
                22,
                weight: _bold,
              ),
            ),
            SizedBox(
              width: 174,
              child: _segments(
                context,
                ['All', 'Mine', 'Ours'],
                filter,
                onFilter,
                small: true,
              ),
            ),
          ],
        ),
        _gap,
        if (count == 0) ...[
          const SizedBox(height: 24),
          _text(
            'No habits scheduled for this day.',
            15,
            center: true,
            color: context.muted,
          ),
        ],
        for (final h in scheduled) ...[
          _tile(context, h),
          const SizedBox(height: 10),
        ],
        if (filter == 2 && count != 0) ...[
          const SizedBox(height: 8),
          _text(
            'Your progress includes your own check-ins\nand anything you do together.',
            14,
            color: context.muted,
            center: true,
          ),
        ],
        if (visible.any((h) => !h.due(day))) ...[
          const SizedBox(height: 24),
          ExpansionTile(
            title: const Text('Other habits'),
            children: [
              for (final h in visible.where((h) => !h.due(day)))
                ListTile(
                  leading: _badge(context, h),
                  title: _text(h.title, 16, lines: 2),
                  onTap: () => _details(context, h),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _meter(int n, int total, Color color, double height) {
    if (total == 0 || total > 16) {
      return LinearProgressIndicator(
        value: total == 0 ? 0 : n / total,
        minHeight: height,
        color: color,
        borderRadius: BorderRadius.circular(8),
      );
    }
    return Row(
      children: [
        for (var i = 0; i < total; i++)
          Expanded(
            child: Container(
              height: height,
              margin: EdgeInsets.only(right: height == 8 ? 5 : 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                color: i < n ? color : color.withValues(alpha: .23),
              ),
            ),
          ),
      ],
    );
  }

  void _details(BuildContext c, Habit h) => _open(c, _Details(repo, h.id, day));

  Widget _tile(BuildContext c, Habit h) {
    final progress = repo.progress(h);
    final log = progress.on(day);
    final done = progress.done(day);
    final tone = c.tone(h);
    final alarm = repo.alarm(h);
    final perUser = h.assignment == Assignment.each;
    final action = log.skipped
        ? 'Unskip'
        : done
        ? 'Undo'
        : h.target > 1
        ? 'Add'
        : 'Complete';
    final timing = alarm.minutes.isEmpty ? _repeatLabel(h) : _alarmLabel(alarm);
    final subtitle = log.skipped
        ? 'Skipped'
        : h.together
        ? 'Together  ·  $timing'
        : perUser
        ? '${done && filter != 2 ? 'You’re done' : 'One each'}  ·  $timing'
        : h.repeat == Repeat.quota
        ? '${progress.weekCount(day)} of ${h.quota} days this week'
        : timing;
    return _panel(
      Column(
        children: [
          Row(
            children: [
              _badge(c, h),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _text(h.title, 17.5, weight: _bold, lines: 2),
                    const SizedBox(height: 4),
                    if (!done && progress.reached(day))
                      _text('Weekly goal met', 13.5, color: tone),
                    if (h.target > 1 && !log.skipped)
                      Row(
                        children: [
                          Flexible(
                            flex: 3,
                            child: _text(
                              '${log.count} of ${h.target} ${h.plural}',
                              13.5,
                              color: c.muted,
                              lines: 2,
                            ),
                          ),
                          _space,
                          Flexible(
                            flex: 2,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 88),
                              child: _meter(log.count, h.target, tone, 6),
                            ),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Icon(
                            log.skipped
                                ? LucideIcons.skipForward
                                : h.together
                                ? LucideIcons.heart
                                : perUser
                                ? LucideIcons.usersRound
                                : LucideIcons.repeat2,
                            color: tone,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _text(
                              subtitle,
                              13.5,
                              color: c.muted,
                              lines: 2,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                tooltip: '$action ${h.title}',
                onPressed: repo.saving || day.isAfter(repo.today)
                    ? null
                    : () {
                        final updated = HabitLog(
                          log.skipped
                              ? log.count
                              : done
                              ? log.count - 1
                              : log.count + 1,
                        );
                        _save(
                          c,
                          () => repo.record(h, day, updated, expectedLog: log),
                        );
                      },
                icon: Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done
                        ? _swatches[h.color]
                        : tone.withValues(alpha: .1),
                    border: done
                        ? null
                        : Border.all(
                            color: tone.withValues(alpha: .8),
                            width: 1.6,
                          ),
                  ),
                  child: Icon(
                    done
                        ? LucideIcons.check
                        : log.skipped
                        ? LucideIcons.undo2
                        : h.target > 1
                        ? LucideIcons.plus
                        : null,
                    color: done ? _purple : tone,
                    size: 20,
                  ),
                ),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          if (filter == 2) ...[
            _gap,
            Divider(height: 1, color: c.line),
            const SizedBox(height: 12),
            if (h.together)
              Row(
                children: [
                  Icon(LucideIcons.heart, color: tone, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _text(
                      'One check-in counts for both of you.',
                      14,
                      color: c.muted,
                    ),
                  ),
                ],
              )
            else
              _partner(c, repo, h, day),
          ],
        ],
      ),
      padding: 15,
      tap: () => _details(c, h),
    );
  }
}

Widget _partner(BuildContext c, HabitRepository repo, Habit h, DateTime day) =>
    Row(
      children: [
        for (final person in [repo.user, repo.partner])
          Expanded(
            child: Builder(
              builder: (c) {
                final p = person == null ? null : repo.progress(h, person);
                final done = p?.reached(day) ?? false;
                final label = person == repo.user ? 'You' : 'Partner';
                final status = done && !p!.done(day)
                    ? ' · Weekly goal met'
                    : p?.on(day).skipped == true
                    ? ' · Skipped'
                    : h.target == 1
                    ? ''
                    : ' · ${p?.on(day).count ?? 0}/${h.target}';
                return Row(
                  children: [
                    Icon(
                      done ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: done ? c.tone(h) : c.muted,
                      size: 18,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: _text(
                        '$label$status',
                        15,
                        weight: _medium,
                        color: done ? c.tone(h) : c.muted,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );

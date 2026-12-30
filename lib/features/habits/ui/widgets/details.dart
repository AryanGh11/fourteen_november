part of '../habits_screen.dart';

class _Details extends StatefulWidget {
  final HabitRepository repo;
  final String id;
  final DateTime day;
  const _Details(this.repo, this.id, this.day);
  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  HabitRepository get repo => widget.repo;
  late DateTime day = widget.day;
  late DateTime month = DateTime.utc(day.year, day.month);

  Future<void> _edit() async {
    final h = repo.habits[widget.id]!;
    final updated = await _open<Habit>(
      context,
      _HabitForm(repo, Habit.fromMap(h.toMap())),
    );
    if (mounted && updated != null && !updated.due(day)) {
      setState(() {
        day = _nextDates(updated, updated.start, 1).first;
        month = DateTime.utc(day.year, day.month);
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: repo,
    builder: (c, _) {
      // Refresh replaces the habit. Keep actions tied to this rendered version.
      final h = repo.habits[widget.id]!;
      final alarm = repo.alarm(h);
      final progress = repo.progress(h);
      final streak = progress.streak(repo.today);
      final date = day;
      final log = progress.on(date);
      final done = progress.done(date);
      final today = date == repo.today;
      return Scaffold(
        appBar: _bar(
          c,
          'Habit details',
          action: TextButton(
            onPressed: repo.saving ? null : _edit,
            child: _text('Edit', 17, weight: _medium, color: c.accent),
          ),
        ),
        body: _page([
          _panel(
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _badge(c, h, size: 54),
                      const SizedBox(width: 15),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _text(h.title, 21, weight: _bold),
                            if (h.description.isNotEmpty)
                              _text(h.description, 15, color: c.muted),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _separator(c, 16),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _info(c, LucideIcons.repeat2, _repeatLabel(h)),
                      _info(c, LucideIcons.bell, _alarmLabel(alarm)),
                      _info(
                        c,
                        h.together
                            ? LucideIcons.heart
                            : h.shared
                            ? LucideIcons.usersRound
                            : LucideIcons.userRound,
                        h.together
                            ? 'Together'
                            : h.shared
                            ? 'One each'
                            : 'Just me',
                        c.tone(h),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _gap,
          Row(
            children: [
              _stat(c, h, streak.current, false),
              _space,
              _stat(c, h, streak.best, true),
            ],
          ),
          _gap,
          _calendar(c, progress),
          if (h.assignment == Assignment.each)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: _panel(_partner(c, repo, h, day), padding: 16),
            ),
          if (h.together)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: _text(
                'Either of you can log ${h.icon == 1 ? 'the call' : 'this habit'} for both of you.',
                14,
                color: c.muted,
                center: true,
              ),
            ),
          if (h.target > 1) ...[
            _gap,
            _panel(
              _row(
                c,
                LucideIcons.target,
                '${log.count} of ${h.target} ${h.plural}',
                tap: () => _change(h, date, log),
              ),
            ),
          ],
          if (!today) ...[
            _gap,
            _text(
              DateFormat.yMMMMd().format(day),
              15,
              color: c.muted,
              center: true,
            ),
          ],
          if (repo.reminderFailed)
            _text(
              'Reminders unavailable. Check notification permissions.',
              14,
              color: c.muted,
            ),
        ]),
        bottomNavigationBar: _footer(
          !h.due(day) || day.isAfter(repo.today)
              ? _button('Not scheduled yet', null)
              : Row(
                  children: [
                    Expanded(
                      flex: 12,
                      child: _button(
                        log.skipped
                            ? 'Unskip'
                            : today
                            ? 'Skip today'
                            : 'Skip day',
                        repo.saving
                            ? null
                            : () => _record(
                                h,
                                date,
                                HabitLog(log.count, !log.skipped),
                                expectedLog: log,
                              ),
                        secondary: true,
                      ),
                    ),
                    _space,
                    Expanded(
                      flex: 23,
                      child: _button(
                        done
                            ? 'Undo'
                            : h.target > 1
                            ? 'Add ${h.unit.toLowerCase()}'
                            : h.together
                            ? 'Done for both'
                            : 'Done',
                        repo.saving
                            ? null
                            : () => _record(
                                h,
                                date,
                                HabitLog(
                                  done
                                      ? log.count - 1
                                      : (log.count + 1).clamp(1, h.target),
                                ),
                                expectedLog: log,
                              ),
                        icon: done ? LucideIcons.undo2 : LucideIcons.check,
                      ),
                    ),
                  ],
                ),
        ),
      );
    },
  );

  Widget _info(BuildContext c, IconData icon, String name, [Color? color]) =>
      Flexible(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color ?? c.muted),
            const SizedBox(width: 6),
            Flexible(
              child: _text(name, 15, weight: _medium, color: color, lines: 2),
            ),
          ],
        ),
      );

  Widget _stat(BuildContext c, Habit h, int n, bool best) {
    final color = best
        ? c.accent
        : c.dark
        ? AppColors.accent
        : const Color(0xFFA94467);
    return Expanded(
      child: _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  best ? LucideIcons.trophy : LucideIcons.flame,
                  size: 19,
                  color: color,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: _text(
                    best ? 'Best streak' : 'Current streak',
                    14,
                    weight: _medium,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _text(
              '$n ${h.repeat == Repeat.quota ? 'week' : 'day'}${n == 1 ? '' : 's'}',
              26,
              weight: _bold,
            ),
          ],
        ),
        color: Color.alphaBlend(
          color.withValues(alpha: .13),
          Theme.of(c).scaffoldBackgroundColor,
        ),
        padding: 15,
      ),
    );
  }

  Widget _calendar(BuildContext c, HabitProgress p) {
    final count = DateTime.utc(month.year, month.month + 1, 0).day;
    final offset = month.weekday % 7;
    return _panel(
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 5, 8, 16),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: month.year <= 1900 && month.month == 1
                      ? null
                      : () => setState(
                          () =>
                              month = DateTime.utc(month.year, month.month - 1),
                        ),
                  icon: const Icon(LucideIcons.chevronLeft, size: 20),
                ),
                Expanded(
                  child: _text(
                    DateFormat.yMMMM().format(month),
                    18,
                    weight: _bold,
                    center: true,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: month.year >= 2200 && month.month == 12
                      ? null
                      : () => setState(
                          () =>
                              month = DateTime.utc(month.year, month.month + 1),
                        ),
                  icon: const Icon(LucideIcons.chevronRight, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                for (final name in _days)
                  Expanded(
                    child: _text(
                      name[0],
                      13,
                      weight: _medium,
                      color: c.muted,
                      center: true,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 7),
            for (var i = 0; i < offset + count; i += 7)
              Row(
                children: [
                  for (var j = i; j < i + 7; j++)
                    Expanded(
                      child: j < offset || j >= offset + count
                          ? const SizedBox()
                          : _date(c, p, month.plusDays(j - offset)),
                    ),
                ],
              ),
            _gap,
            _text(
              'Tap a past day to update it.',
              13,
              color: c.muted,
              center: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _date(BuildContext c, HabitProgress p, DateTime d) {
    final h = p.habit;
    final active = !d.isAfter(repo.today) && h.due(d);
    final done = active && p.done(d);
    final log = p.on(d);
    return InkWell(
      onTap: active ? () => _change(h, d, log) : null,
      child: Center(
        child: Container(
          width: 33,
          height: 33,
          margin: const EdgeInsets.symmetric(vertical: 2.5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done
                ? _swatches[h.color]
                : active && log.count > 0
                ? c.tone(h).withValues(alpha: .24)
                : null,
            border: d == day ? Border.all(color: c.tone(h), width: 1.6) : null,
          ),
          child: Text(
            '${d.day}',
            style:
                _style(
                  15,
                  active ? _medium : FontWeight.w400,
                  done
                      ? _purple
                      : d == day
                      ? c.tone(h)
                      : c.muted,
                ).copyWith(
                  decoration: active && log.skipped
                      ? TextDecoration.lineThrough
                      : null,
                ),
          ),
        ),
      ),
    );
  }

  Future<void> _record(
    Habit h,
    DateTime date,
    HabitLog log, {
    required HabitLog expectedLog,
    bool correction = false,
  }) async {
    final saved = await _save(
      context,
      () => repo.record(
        h,
        date,
        log,
        expectedLog: expectedLog,
        correction: correction,
      ),
    );
    if (saved && mounted) {
      setState(() => day = date);
    }
  }

  Future<void> _change(Habit h, DateTime date, HabitLog log) async {
    if (date.isAfter(repo.today) || !h.due(date)) return;
    var count = log.count.clamp(0, h.target);
    final result = await _sheet<HabitLog>(
      context,
      StatefulBuilder(
        builder: (c, update) => Column(
          children: [
            _text(DateFormat.yMMMMd().format(date), 22, weight: _bold),
            _gap,
            if (h.target > 1) ...[
              _row(
                c,
                LucideIcons.target,
                h.plural,
                control: _step(
                  c,
                  count,
                  (n) => update(() => count = n),
                  min: 0,
                  max: h.target,
                ),
              ),
              _gap,
            ],
            _button(
              h.target > 1
                  ? 'Save progress'
                  : log.count > 0 && !log.skipped
                  ? 'Undo'
                  : 'Mark done',
              () => Navigator.pop(
                c,
                HabitLog(
                  h.target > 1
                      ? count
                      : log.count > 0 && !log.skipped
                      ? 0
                      : 1,
                ),
              ),
            ),
            _gap,
            _button(
              log.skipped ? 'Unskip' : 'Skip day',
              () => Navigator.pop(c, HabitLog(log.count, !log.skipped)),
              secondary: true,
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      await _record(h, date, result, expectedLog: log, correction: true);
    }
  }
}

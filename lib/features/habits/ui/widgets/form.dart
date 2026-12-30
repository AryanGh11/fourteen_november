part of '../habits_screen.dart';

class _HabitForm extends StatefulWidget {
  final HabitRepository repo;
  final Habit initial;
  final String? original;
  _HabitForm(this.repo, this.initial)
    : original = repo.habits.containsKey(initial.id) ? initial.snapshot : null;
  @override
  State<_HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<_HabitForm> {
  late Habit h = widget.initial;
  late HabitReminders alarm = widget.repo.alarm(h);
  bool get editing => widget.original != null;
  bool busy = false;

  Future<void> _submit() async {
    if (h.shared && !editing) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Share this habit?'),
          content: const Text(
            'Shared habits and check-ins are stored online without sign-in. Anyone with access to the project API can read or change them. Keep sensitive details in Just me.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Share habit'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
    }
    setState(() => busy = true);
    final saved = await _save(
      context,
      () => widget.repo.save(h, alarm, original: widget.original),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, widget.repo.habits[h.id]);
    } else {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    final validDates = _nextDates(h, h.start, 1).isNotEmpty;
    final start = h.start == widget.repo.today
        ? 'Today'
        : DateFormat.MMMd().format(h.start);
    final end = h.end == null ? 'No end' : DateFormat.MMMd().format(h.end!);
    return Scaffold(
      appBar: _bar(c, editing ? 'Edit habit' : 'New habit', close: true),
      body: AbsorbPointer(
        absorbing: busy,
        child: _page([
          _panel(
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(
                    children: [
                      InkWell(
                        onTap: _chooseIcon,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _badge(c, h, size: 54),
                            if (h.icon != 4)
                              Positioned(
                                right: -5,
                                bottom: -5,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppColors.primary,
                                    border: Border.all(color: c.card, width: 2),
                                  ),
                                  child: const Icon(
                                    LucideIcons.pencil,
                                    size: 11,
                                    color: _purple,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          children: [
                            _input(
                              h.title,
                              'Habit title',
                              true,
                              (s) => h.title = s,
                            ),
                            _input(
                              h.description,
                              'Description (optional)',
                              false,
                              (s) => h.description = s,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _separator(c, 16),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < _swatches.length; i++)
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => h.color = i),
                            child: Center(
                              child: Container(
                                width: 36,
                                height: 36,
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    width: 1.5,
                                    color: h.color == i
                                        ? _swatches[i]
                                        : Colors.transparent,
                                  ),
                                ),
                                child: CircleAvatar(
                                  backgroundColor: _swatches[i],
                                  child: h.color == i
                                      ? const Icon(
                                          LucideIcons.check,
                                          color: _purple,
                                          size: 16,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _heading('Who’s it for?'),
          _segments(
            c,
            ['Just me', 'Both of us'],
            h.shared ? 1 : 0,
            editing
                ? null
                : (i) => setState(
                    () => h.assignment = i == 0
                        ? Assignment.personal
                        : Assignment.together,
                  ),
            icons: [LucideIcons.userRound, LucideIcons.usersRound],
          ),
          const SizedBox(height: 10),
          if (h.shared)
            _panel(
              _row(
                c,
                h.together ? LucideIcons.heart : LucideIcons.usersRound,
                'Check-in',
                value: h.together ? 'One for both' : 'One each',
                height: 56,
                tap: editing ? null : _sharing,
              ),
            )
          else
            Row(
              children: [
                const SizedBox(width: 6),
                Icon(LucideIcons.lockKeyhole, size: 15, color: c.muted),
                const SizedBox(width: 7),
                Expanded(
                  child: _text(
                    'This habit only appears on your list.',
                    14,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          _heading('Schedule'),
          _panel(
            Column(
              children: [
                _row(
                  c,
                  LucideIcons.repeat2,
                  'Repeat',
                  value: _repeatLabel(h),
                  tap: () async {
                    final result = await _open<Habit>(c, _Schedule(h));
                    if (mounted && result != null) setState(() => h = result);
                  },
                ),
                _separator(c),
                _row(
                  c,
                  LucideIcons.target,
                  '${h.plural[0].toUpperCase()}${h.plural.substring(1)} per day',
                  control: _step(
                    c,
                    h.target,
                    (n) => setState(() => h.target = n),
                  ),
                ),
                if (!h.shared || h.target > 1 || h.unit != 'Time') ...[
                  _separator(c),
                  _row(c, LucideIcons.ruler, 'Unit', value: h.unit, tap: _unit),
                ],
                _separator(c),
                _row(
                  c,
                  LucideIcons.calendarDays,
                  'Dates',
                  value: '$start – $end',
                  tap: _dates,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _panel(
            _row(
              c,
              LucideIcons.bell,
              'Reminders',
              height: 56,
              value: _alarmLabel(alarm),
              tap: () async {
                final result = await _open<HabitReminders>(
                  c,
                  _ReminderForm(h, alarm),
                );
                if (mounted && result != null) setState(() => alarm = result);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: _text(
              'On your phone, in your local time.',
              13,
              color: c.muted,
            ),
          ),
          if (!validDates)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _text(
                'No scheduled days in this range. Adjust Repeat or Dates.',
                14,
                color: Theme.of(c).colorScheme.error,
              ),
            ),
          if (editing)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _text(
                'Who checks in stays fixed. Changes to the schedule and daily goal also apply to your history.',
                13,
                color: c.muted,
              ),
            ),
        ]),
      ),
      bottomNavigationBar: _footer(
        _button(
          busy
              ? 'Saving…'
              : editing
              ? 'Save changes'
              : 'Create habit',
          busy || h.title.isEmpty || !validDates ? null : _submit,
        ),
      ),
    );
  }

  Widget _input(
    String value,
    String hint,
    bool title,
    ValueChanged<String> change,
  ) {
    final style = _style(
      title ? 21 : 15,
      title ? _bold : FontWeight.w400,
      title ? context.ink : context.muted,
    );
    return TextFormField(
      initialValue: value,
      maxLength: title ? 80 : 240,
      textInputAction: title ? TextInputAction.next : TextInputAction.done,
      onChanged: (s) => setState(() => change(s.trim())),
      textDirection: Bidi.detectRtlDirectionality(value)
          ? TextDirection.rtl
          : TextDirection.ltr,
      style: style,
      decoration: InputDecoration(
        isDense: true,
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 3),
        counterText: '',
        hintText: hint,
        hintStyle: style.copyWith(
          color: context.muted,
          fontWeight: title ? _medium : FontWeight.w400,
        ),
      ),
    );
  }

  Future<void> _chooseIcon() async {
    final i = await _sheet<int>(
      context,
      Column(
        children: [
          _text('Choose an icon', 22, weight: _bold),
          _gap,
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              for (var i = 0; i < _icons.length; i++)
                InkWell(
                  onTap: () => Navigator.pop(context, i),
                  child: _badge(
                    context,
                    Habit(
                      id: '',
                      owner: '',
                      start: h.start,
                      color: h.color,
                      icon: i,
                    ),
                    size: 54,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    if (mounted && i != null) setState(() => h.icon = i);
  }

  Future<void> _unit() async {
    final unit = await _sheet<String>(
      context,
      Column(
        children: [
          _text('Unit', 22, weight: _bold),
          _gap,
          for (final name in [
            'Time',
            'Glass',
            'Page',
            'Minute',
            'Hour',
            'Step',
            'Entry',
            'Cup',
            'Session',
            'Rep',
          ])
            ListTile(
              title: Text(name),
              trailing: h.unit == name ? const Icon(LucideIcons.check) : null,
              onTap: () => Navigator.pop(context, name),
            ),
        ],
      ),
    );
    if (mounted && unit != null) setState(() => h.unit = unit);
  }

  Future<void> _sharing() async {
    var selected = h.assignment;
    final result = await _sheet<Assignment>(
      context,
      StatefulBuilder(
        builder: (c, update) => Column(
          children: [
            _text('How do we check in?', 22, weight: _bold),
            const SizedBox(height: 6),
            _text('You can choose this for each habit.', 15, color: c.muted),
            const SizedBox(height: 26),
            _choice(
              c,
              'One for both',
              'Either of us can check in for both.',
              selected == Assignment.together,
              () => update(() => selected = Assignment.together),
              icon: LucideIcons.heart,
            ),
            const SizedBox(height: 12),
            _choice(
              c,
              'One each',
              'We each log our own progress.',
              selected == Assignment.each,
              () => update(() => selected = Assignment.each),
              icon: LucideIcons.usersRound,
            ),
            const SizedBox(height: 38),
            _button('Save', () => Navigator.pop(c, selected)),
          ],
        ),
      ),
    );
    if (mounted && result != null) setState(() => h.assignment = result);
  }

  Future<void> _dates() async {
    var start = h.start;
    var end = h.end;
    final ok = await _sheet<bool>(
      context,
      StatefulBuilder(
        builder: (c, update) => Column(
          children: [
            _text('Dates', 22, weight: _bold),
            _gap,
            _row(
              c,
              LucideIcons.calendarDays,
              'Starts',
              value: DateFormat.yMMMd().format(start),
              tap: () async {
                final picked = await _pickDate(c, start);
                if (c.mounted && picked != null) {
                  update(() {
                    start = picked;
                    if (end?.isBefore(start) == true) end = null;
                  });
                }
              },
            ),
            _row(
              c,
              LucideIcons.calendarDays,
              'Ends',
              value: end == null ? 'No end' : DateFormat.yMMMd().format(end!),
              tap: () async {
                final picked = await _pickDate(c, end ?? start, min: start);
                if (c.mounted && picked != null) update(() => end = picked);
              },
            ),
            if (end != null)
              TextButton(
                onPressed: () => update(() => end = null),
                child: const Text('Remove end date'),
              ),
            _gap,
            _button('Save', () => Navigator.pop(c, true)),
          ],
        ),
      ),
    );
    if (mounted && ok == true) {
      setState(() {
        h.start = start;
        h.end = end;
      });
    }
  }
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart' show Bidi, DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:fourteen_november/theme/app_colors.dart';
import 'package:fourteen_november/shared/app_messenger.dart';
import 'package:fourteen_november/shared/default_app_bar.dart';
import 'package:fourteen_november/features/habits/domain/habit.dart';
import 'package:fourteen_november/features/habits/data/habit_repository.dart';

part 'widgets/day.dart';
part 'widgets/form.dart';
part 'widgets/common.dart';
part 'widgets/details.dart';
part 'widgets/schedule.dart';
part 'widgets/reminders.dart';

class HabitsScreen extends StatefulWidget {
  final HabitRepository? repository;
  const HabitsScreen({super.key, this.repository});

  @override
  State<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends State<HabitsScreen>
    with WidgetsBindingObserver {
  late final repo = widget.repository ?? HabitRepository.current();
  late DateTime day = repo?.today ?? habitDay(DateTime.now());
  late DateTime today = day;
  int filter = 0;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    repo?.refresh();
    timer = Timer.periodic(const Duration(minutes: 1), (_) => _rollOver());
  }

  @override
  void dispose() {
    timer?.cancel();
    repo?.cancelRefresh();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _rollOver() {
    if (repo == null || repo!.today == today) return;
    setState(() {
      if (day == today) day = repo!.today;
      today = repo!.today;
    });
    repo!.reschedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _rollOver();
      repo?.refresh();
    }
  }

  Future<void> _add([int? starter]) async {
    final habit = Habit(id: ID.unique(), owner: repo!.user, start: repo!.today);
    if (starter != null) {
      habit.icon = starter;
      habit.title = ['Drink water', 'Goodnight call', 'Read a book'][starter];
      habit.color = [6, 1, 5][starter];
      if (starter == 0) {
        habit.unit = 'Glass';
        habit.target = 8;
      }
      if (starter == 1) habit.assignment = Assignment.together;
    }
    final saved = await _open<Habit>(context, _HabitForm(repo!, habit));
    if (mounted && saved != null) {
      setState(() {
        filter = 0;
        day = _nextDates(saved, saved.start, 1).firstOrNull ?? saved.start;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = repo;
    if (r == null) {
      return Scaffold(
        appBar: _bar(context, 'Habits'),
        body: const Center(child: Text('Select your profile on Home first.')),
      );
    }
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) {
        final first = r.habits.isEmpty;
        return Scaffold(
          appBar: _bar(
            context,
            'Habits',
            action: first
                ? null
                : IconButton(
                    tooltip: 'Choose date',
                    icon: const Icon(LucideIcons.calendarDays, size: 23),
                    onPressed: () async {
                      final picked = await _pickDate(context, day);
                      if (mounted && picked != null) {
                        setState(() => day = picked);
                      }
                    },
                  ),
          ),
          body: RefreshIndicator(
            onRefresh: r.refresh,
            child: _page([
              if (r.syncFailed)
                TextButton.icon(
                  onPressed: r.syncing ? null : r.refresh,
                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                  label: const Text('Shared habits unavailable. Tap to retry.'),
                ),
              if (r.reminderFailed)
                const Text(
                  'Reminders unavailable. Check notification permissions.',
                  textAlign: TextAlign.center,
                ),
              if (first)
                ..._intro(context, _add)
              else ...[
                _Week(r, day, (d) => setState(() => day = d)),
                const SizedBox(height: 17),
                _Today(
                  repo: r,
                  day: day,
                  filter: filter,
                  onFilter: (i) => setState(() => filter = i),
                ),
              ],
            ], bottom: first ? 20 : 98),
          ),
          bottomNavigationBar: first
              ? _footer(_button('Create a habit', _add))
              : null,
          floatingActionButton: first
              ? null
              : FloatingActionButton(
                  heroTag: null,
                  tooltip: 'New habit',
                  elevation: 0,
                  backgroundColor: AppColors.primary,
                  foregroundColor: _purple,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  onPressed: _add,
                  child: const Icon(LucideIcons.plus, size: 26),
                ),
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
        );
      },
    );
  }
}

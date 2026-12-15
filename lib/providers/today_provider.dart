// lib/providers/today_provider.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: the derived providers (daily limit, days left, today's list) once
// P1's expensesProvider and settingsProvider land, and P3's app lifecycle.
//
// ONE "today" for the whole app (review round 2). Every screen that depends
// on the date watches todayProvider, so Home, the daily limit and the Today
// list can never disagree about which day it is, and they all move to the
// new day together.
//
// WHEN IT CHANGES
// - At local midnight: a timer is armed for the next local midnight
//   (DST-safe: computed as a calendar date, not "now + 24 h").
// - When the app comes back to the foreground: timers do not run while the
//   phone sleeps, and the user may have changed the clock or time zone.
//   P3 calls `ref.read(todayProvider.notifier).refresh()` on
//   AppLifecycleState.resumed.
// State is only replaced when the DAY changes, so watchers do not rebuild
// on every resume.
//
// PROPOSED CONTRACT (TASKS.md Day 1 lock: needs team approval):
//   NotifierProvider<TodayNotifier, DateTime>  state: local date, 00:00
//   action: refresh()  (no loading/error state: synchronous, never fails)
//   clockProvider / dayTimerProvider: overridden only in tests.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/date_cycle_utils.dart';

/// The phone clock. Tests override it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Creates the midnight timer. Tests override it to fire on demand.
final dayTimerProvider = Provider<Timer Function(Duration, void Function())>(
  (ref) => Timer.new,
);

final todayProvider = NotifierProvider<TodayNotifier, DateTime>(
  TodayNotifier.new,
);

class TodayNotifier extends Notifier<DateTime> {
  Timer? _midnight;

  @override
  DateTime build() {
    ref.onDispose(_cancel);
    final now = ref.watch(clockProvider)();
    _arm(now);
    return dateOnly(now);
  }

  /// Re-reads the clock. Call on app resume. Changes the state only if the
  /// local date changed (forward OR backward: a clock or time-zone change
  /// is followed, so "today" always matches the phone).
  void refresh() {
    if (!ref.mounted) return;
    final now = ref.read(clockProvider)();
    final day = dateOnly(now);
    if (day != state) state = day;
    _arm(now);
  }

  /// One timer at a time, for the next local midnight after [now].
  void _arm(DateTime now) {
    _cancel();
    final local = now.toLocal();
    // DateTime(y, m, d + 1) is the next calendar day at 00:00 local time;
    // the constructor handles month/year ends and DST (a day may be 23 or
    // 25 hours). If midnight does not exist (DST jump at 00:00), Dart gives
    // the first valid time that day, which is still the right date.
    final next = DateTime(local.year, local.month, local.day + 1);
    var wait = next.difference(local);
    if (wait <= Duration.zero) wait = const Duration(seconds: 1);
    // A second of margin, so the timer never fires a hair before midnight
    // and re-arms for the same day.
    _midnight = ref.read(dayTimerProvider)(
      wait + const Duration(seconds: 1),
      refresh,
    );
  }

  void _cancel() {
    _midnight?.cancel();
    _midnight = null;
  }
}

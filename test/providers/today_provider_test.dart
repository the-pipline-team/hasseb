// test/providers/today_provider_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// One shared "today": moves at local midnight and on resume, only when the
// date really changes, with exactly one live timer.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/providers/today_provider.dart';

class FakeTimer implements Timer {
  FakeTimer(this.duration, this.callback);
  final Duration duration;
  final void Function() callback;
  bool cancelled = false;

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;

  void fire() {
    if (!cancelled) callback();
  }
}

void main() {
  late DateTime now;
  late List<FakeTimer> timers;
  late ProviderContainer container;

  Iterable<FakeTimer> live() => timers.where((t) => !t.cancelled);

  setUp(() {
    now = DateTime(2028, 3, 14, 23);
    timers = [];
    container = ProviderContainer.test(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        dayTimerProvider.overrideWithValue((duration, callback) {
          final timer = FakeTimer(duration, callback);
          timers.add(timer);
          return timer;
        }),
      ],
    );
  });

  test('starts on the local date and arms one timer for midnight', () {
    expect(container.read(todayProvider), DateTime(2028, 3, 14));
    expect(live(), hasLength(1));
    expect(
      live().single.duration,
      const Duration(hours: 1, seconds: 1),
      reason: '23:00 → midnight, plus one second of margin',
    );
  });

  test('midnight moves to the new day and re-arms', () {
    final days = <DateTime>[];
    container.listen(todayProvider, (_, next) => days.add(next));
    container.read(todayProvider);

    now = DateTime(2028, 3, 15, 0, 0, 1);
    live().single.fire();
    expect(container.read(todayProvider), DateTime(2028, 3, 15));
    expect(days, [DateTime(2028, 3, 15)]);
    expect(live(), hasLength(1));
    expect(
      live().single.duration,
      const Duration(hours: 24),
      reason: '00:00:01 → next midnight (23:59:59) + 1 s margin',
    );
  });

  test('month and year ends', () {
    now = DateTime(2028, 12, 31, 23, 30);
    container.read(todayProvider);
    now = DateTime(2029, 1, 1, 0, 0, 1);
    live().single.fire();
    expect(container.read(todayProvider), DateTime(2029, 1, 1));
  });

  test('resume on the same day does not notify watchers', () {
    var notified = 0;
    container.listen(todayProvider, (_, _) => notified++);
    container.read(todayProvider);
    now = DateTime(2028, 3, 14, 23, 50);
    container.read(todayProvider.notifier).refresh();
    expect(notified, 0);
    expect(live(), hasLength(1), reason: 'old timer replaced, not added');
  });

  test('resume after the phone slept past midnight (timer never ran)', () {
    container.read(todayProvider);
    now = DateTime(2028, 3, 16, 9); // two days later
    container.read(todayProvider.notifier).refresh();
    expect(container.read(todayProvider), DateTime(2028, 3, 16));
  });

  test('a clock moved back is followed', () {
    container.read(todayProvider);
    now = DateTime(2028, 3, 13, 12);
    container.read(todayProvider.notifier).refresh();
    expect(container.read(todayProvider), DateTime(2028, 3, 13));
  });

  test('many resumes still leave exactly one live timer', () {
    container.read(todayProvider);
    for (var i = 0; i < 20; i++) {
      container.read(todayProvider.notifier).refresh();
    }
    expect(live(), hasLength(1));
  });

  test('dispose cancels the timer; a late fire does nothing', () {
    container.read(todayProvider);
    final timer = live().single;
    container.dispose();
    expect(timer.cancelled, isTrue);
    expect(timer.fire, returnsNormally);
  });
}

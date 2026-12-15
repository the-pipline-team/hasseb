// test/providers/history_filter_provider_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T3 / P2-T5)

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/providers/history_filter_provider.dart';

void main() {
  ProviderContainer containerAt(DateTime now) => ProviderContainer.test(
    overrides: [
      historyFilterProvider.overrideWith(
        () => HistoryFilterNotifier(clock: () => now),
      ),
    ],
  );

  test('starts on the current calendar month, page 1, no search', () {
    final c = containerAt(DateTime(2028, 3, 15));
    final f = c.read(historyFilterProvider);
    expect(
      (f.year, f.month, f.pages, f.query, f.category),
      (2028, 3, 1, '', null),
    );
  });

  test('actions update state; every action but loadMore resets the page', () {
    final c = containerAt(DateTime(2028, 1, 10));
    final n = c.read(historyFilterProvider.notifier);
    n.loadMore();
    n.loadMore();
    expect(c.read(historyFilterProvider).pages, 3);
    n.search('uber');
    expect(c.read(historyFilterProvider).pages, 1);
    n.loadMore();
    n.selectCategory(ExpenseCategory.transport);
    expect(c.read(historyFilterProvider).pages, 1);
    n.previousMonth();
    final f = c.read(historyFilterProvider);
    expect((f.year, f.month), (2027, 12));
    expect(f.query, 'uber', reason: 'month change keeps the search');
    n.nextMonth();
    n.showMonth(2028, 5);
    expect(c.read(historyFilterProvider).month, 5);
    n.clear();
    expect(c.read(historyFilterProvider).query, '');
    expect(c.read(historyFilterProvider).category, isNull);
  });

  test('listeners are notified on change', () {
    final c = containerAt(DateTime(2028, 3, 1));
    var calls = 0;
    c.listen(historyFilterProvider, (_, _) => calls++);
    c.read(historyFilterProvider.notifier).search('x');
    expect(calls, 1);
  });
}

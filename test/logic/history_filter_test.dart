// test/logic/history_filter_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T3 / P2-T5)
// Filter reset, pagination without duplicates, calendar months, search.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/logic/history_filter.dart';
import 'package:hasseb/models/expense.dart';

var _n = 0;

Expense exp(
  DateTime date, {
  String? id,
  String title = 'lunch',
  double amount = 10,
  ExpenseCategory category = ExpenseCategory.food,
  String? note,
}) => Expense.egp(
  id: id ?? 'e${_n++}',
  title: title,
  amount: amount,
  category: category,
  wallet: Wallet.values.first,
  date: date,
  savedAt: date,
  note: note,
);

void main() {
  final march = HistoryFilter.forMonthOf(DateTime(2028, 3, 15));

  group('HistoryFilter', () {
    test('forMonthOf picks the calendar month, page 1', () {
      expect(march.year, 2028);
      expect(march.month, 3);
      expect(march.pages, 1);
    });

    test('every change except nextPage resets to page 1', () {
      final loaded = march.nextPage().nextPage();
      expect(loaded.pages, 3);
      expect(loaded.withQuery('x').pages, 1);
      expect(loaded.withCategory(ExpenseCategory.food).pages, 1);
      expect(loaded.withMonth(2028, 4).pages, 1);
      expect(loaded.previousMonth().pages, 1);
      expect(loaded.cleared().pages, 1);
    });

    test('month change keeps search and category; cleared() keeps month', () {
      final f = march.withQuery('uber').withCategory(ExpenseCategory.transport);
      final april = f.nextMonth();
      expect(april.month, 4);
      expect(april.query, 'uber');
      expect(april.category, ExpenseCategory.transport);
      final c = f.cleared();
      expect(c.query, '');
      expect(c.category, isNull);
      expect(c.month, 3);
    });

    test('year rollover both ways', () {
      final jan = HistoryFilter.forMonthOf(DateTime(2028, 1, 5));
      expect(jan.previousMonth().year, 2027);
      expect(jan.previousMonth().month, 12);
      final dec = HistoryFilter.forMonthOf(DateTime(2027, 12, 5));
      expect(dec.nextMonth().year, 2028);
      expect(dec.nextMonth().month, 1);
    });

    test('value equality', () {
      expect(march.withQuery('a'), march.withQuery('a'));
      expect(march.withQuery('a'), isNot(march.withQuery('b')));
    });
  });

  group('filterExpenses', () {
    test('calendar month only, newest first', () {
      final page = filterExpenses([
        exp(DateTime(2028, 2, 29), id: 'feb'),
        exp(DateTime(2028, 3, 1), id: 'm1'),
        exp(DateTime(2028, 3, 31, 23, 59), id: 'm31'),
        exp(DateTime(2028, 4, 1), id: 'apr'),
      ], march);
      expect(page.items.map((e) => e.id), ['m31', 'm1']);
      expect(page.totalMatches, 2);
      expect(page.hasMore, isFalse);
    });

    test('30 per page; load more adds 30; no duplicates, none skipped', () {
      // 65 expenses, many on the SAME day to test the stable tie order.
      final all = [
        for (var i = 0; i < 65; i++)
          exp(
            DateTime(2028, 3, 1 + i % 3),
            id: 'id${i.toString().padLeft(2, '0')}',
          ),
      ];
      final p1 = filterExpenses(all, march);
      expect(p1.items.length, 30);
      expect(p1.hasMore, isTrue);
      final p2 = filterExpenses(all, march.nextPage());
      expect(p2.items.length, 60);
      expect(p2.items.take(30), p1.items, reason: 'page 1 unchanged');
      final p3 = filterExpenses(all, march.nextPage().nextPage());
      expect(p3.items.length, 65);
      expect(p3.hasMore, isFalse);
      expect(p3.items.map((e) => e.id).toSet().length, 65);
      // Same input in another order → same pages.
      final shuffled = filterExpenses(all.reversed.toList(), march.nextPage());
      expect(shuffled.items, p2.items);
    });

    test('exactly 30 → no "load more"', () {
      final all = [for (var i = 0; i < 30; i++) exp(DateTime(2028, 3, 2))];
      expect(filterExpenses(all, march).hasMore, isFalse);
    });

    test('a duplicated ID is shown once', () {
      final e = exp(DateTime(2028, 3, 2), id: 'dup');
      final page = filterExpenses([e, e, exp(DateTime(2028, 3, 3))], march);
      expect(page.items.where((x) => x.id == 'dup').length, 1);
      expect(page.totalMatches, 2);
    });

    test('category filter', () {
      final page = filterExpenses([
        exp(DateTime(2028, 3, 2), category: ExpenseCategory.food),
        exp(DateTime(2028, 3, 2), category: ExpenseCategory.transport),
      ], march.withCategory(ExpenseCategory.transport));
      expect(page.items.single.category, ExpenseCategory.transport);
    });

    test('search: title or note, case, Arabic variants and digits', () {
      final all = [
        exp(DateTime(2028, 3, 2), id: 'a', title: 'Uber to uni'),
        exp(DateTime(2028, 3, 2), id: 'b', title: 'قهوة'),
        exp(DateTime(2028, 3, 2), id: 'c', title: 'x', note: 'room 35'),
        exp(DateTime(2028, 3, 2), id: 'd', title: 'أكل'),
      ];
      List<String> ids(String q) => filterExpenses(
        all,
        march.withQuery(q),
      ).items.map((e) => e.id).toList();
      expect(ids('UBER'), ['a']);
      expect(ids('قهوه'), ['b']); // ة written as ه
      expect(ids('٣٥'), ['c']); // Arabic digits, found in the note
      expect(ids('اكل'), ['d']); // أ written as ا
      expect(ids('   '), hasLength(4)); // blank search = no search
      expect(ids('nothing'), isEmpty);
    });

    test('empty input → empty page, no "load more"', () {
      final page = filterExpenses([], march);
      expect(page.isEmpty, isTrue);
      expect(page.hasMore, isFalse);
    });
  });

  group('todayExpenses', () {
    test('local day only, newest first, duplicates once', () {
      final today = DateTime(2028, 3, 5, 14);
      final dup = exp(DateTime(2028, 3, 5, 9), id: 'morning');
      final list = todayExpenses([
        dup,
        dup,
        exp(DateTime(2028, 3, 5, 20), id: 'evening'),
        exp(DateTime(2028, 3, 4, 23, 59), id: 'yesterday'),
        exp(DateTime(2028, 3, 6), id: 'tomorrow'),
      ], today);
      expect(list.map((e) => e.id), ['evening', 'morning']);
    });
  });

  group('two-stage filtering gives exactly the old results', () {
    // The algorithm before HistoryMonth, kept as the reference.
    ExpensePage reference(List<Expense> all, HistoryFilter f) {
      final needle = normalizeSearch(f.query.trim());
      final seen = <String>{};
      final matches = <Expense>[];
      for (final e in all) {
        if (!seen.add(e.id)) continue;
        final d = e.date.toLocal();
        if (d.year != f.year || d.month != f.month) continue;
        if (f.category != null && e.category != f.category) continue;
        if (needle.isNotEmpty &&
            !normalizeSearch(e.title).contains(needle) &&
            !normalizeSearch(e.note ?? '').contains(needle)) {
          continue;
        }
        matches.add(e);
      }
      matches.sort(newestFirst);
      final shown = (f.pages * historyPageSize).clamp(0, matches.length);
      return ExpensePage(
        items: matches.take(shown).toList(),
        totalMatches: matches.length,
        hasMore: shown < matches.length,
      );
    }

    final random = Random(7);
    const titles = ['قهوة', 'قهوه', 'Lunch', 'أكل', 'اكل', 'Uber ٣٥', 'bus'];
    final all = [
      for (var i = 0; i < 2000; i++)
        exp(
          DateTime(
            2028,
            1 + random.nextInt(4),
            1 + random.nextInt(28),
            random.nextInt(24),
            random.nextInt(60),
          ),
          // ~5% duplicate IDs, the same ID in different months
          id: 'id-${random.nextInt(1900)}',
          title: titles[random.nextInt(titles.length)],
          category: ExpenseCategory
              .values[random.nextInt(ExpenseCategory.values.length)],
          note: random.nextBool() ? null : 'note ${titles[random.nextInt(7)]}',
        ),
    ];

    test('2,000 expenses, every month × query × category × pages', () {
      for (final month in [1, 2, 3, 4, 5]) {
        final prepared = HistoryMonth.of(all, 2028, month);
        for (final query in ['', 'قهوة', 'اكل', '35', 'NOTE', 'zzz', ' bus ']) {
          for (final category in [null, ...ExpenseCategory.values]) {
            for (final pages in [1, 2, 9]) {
              final f = HistoryFilter(
                year: 2028,
                month: month,
                query: query,
                category: category,
                pages: pages,
              );
              final want = reference(all, f);
              for (final got in [
                filterMonth(prepared, f),
                filterExpenses(all, f),
              ]) {
                expect(got.items, want.items, reason: '$f');
                expect(got.totalMatches, want.totalMatches, reason: '$f');
                expect(got.hasMore, want.hasMore, reason: '$f');
              }
            }
          }
        }
      }
    });

    test('a prepared month for another month is a programming error', () {
      final prepared = HistoryMonth.of(all, 2028, 1);
      expect(
        () => filterMonth(prepared, const HistoryFilter(year: 2028, month: 2)),
        throwsA(isA<AssertionError>()),
      );
    });

    test('the prepared month cannot be changed by callers', () {
      final prepared = HistoryMonth.of(all, 2028, 1);
      expect(() => prepared.items.clear(), throwsUnsupportedError);
      final page = filterMonth(
        prepared,
        const HistoryFilter(year: 2028, month: 1),
      );
      expect(() => page.items.clear(), throwsUnsupportedError);
    });
  });
}

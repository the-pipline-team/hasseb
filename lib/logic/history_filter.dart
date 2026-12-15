// lib/logic/history_filter.dart
//
// Owner: P2 — Logic and Networking (task P2-T3)
// Used by: P2's historyFilterProvider / filteredExpensesProvider, which feed
// P5's History page; todayExpenses feeds P4's Home list.
//
// History uses CALENDAR months (TASKS.md: "History and Statistics use
// calendar months; Home uses the allowance cycle").
//
// RULES
// - One month at a time, newest first; ties keep a stable order by ID, so
//   "load more" never shows an expense twice or skips one.
// - Search matches the title and the note, ignoring case, Arabic/Persian
//   digits and common Arabic letter variants (أ/إ/آ → ا, ة → ه, ى → ي).
// - Changing the month, search or category goes back to page 1.
// - Pages hold [historyPageSize] (30) items; "load more" adds a page.
// - An ID that appears twice: the first record wins, before the month
//   filter (unique_expenses.dart, the same rule as Home and Statistics).
//
// EFFICIENCY (two stages): [HistoryMonth.of] does the heavy work ONCE per
// expense list and month: duplicate check over the whole history, month
// filter, sort, and search normalization of every title and note.
// [filterMonth] runs per keystroke / category tap / "load more" and only
// compares prepared strings: no sort, no normalizing, no full-history pass.
//
// PURE DART: no Flutter or Riverpod imports.

import '../core/utils/date_cycle_utils.dart';
import '../enums/category.dart';
import '../models/expense.dart';
import 'quick_add_parser.dart' show normalizeDigits;
import 'unique_expenses.dart';

/// Items per History page (TASKS.md: 30-item pagination).
const int historyPageSize = 30;

/// What the History screen is showing. Immutable: every change makes a new
/// filter, and every change except [nextPage] resets to page 1.
class HistoryFilter {
  const HistoryFilter({
    required this.year,
    required this.month,
    this.query = '',
    this.category,
    this.pages = 1,
  }) : assert(month >= 1 && month <= 12),
       assert(pages >= 1);

  /// The calendar month that contains [today] (local time), page 1.
  factory HistoryFilter.forMonthOf(DateTime today) {
    final local = today.toLocal();
    return HistoryFilter(year: local.year, month: local.month);
  }

  final int year;
  final int month;

  /// Search text as typed. Empty = no search.
  final String query;

  /// `null` = all categories.
  final ExpenseCategory? category;

  /// How many pages are loaded (1 = the first 30 items).
  final int pages;

  /// Shows another calendar month (page 1, search and category kept).
  HistoryFilter withMonth(int year, int month) =>
      HistoryFilter(year: year, month: month, query: query, category: category);

  /// The month before this one.
  HistoryFilter previousMonth() =>
      month == 1 ? withMonth(year - 1, 12) : withMonth(year, month - 1);

  /// The month after this one.
  HistoryFilter nextMonth() =>
      month == 12 ? withMonth(year + 1, 1) : withMonth(year, month + 1);

  /// New search text (page 1).
  HistoryFilter withQuery(String query) =>
      HistoryFilter(year: year, month: month, query: query, category: category);

  /// New category, or `null` for all (page 1).
  HistoryFilter withCategory(ExpenseCategory? category) =>
      HistoryFilter(year: year, month: month, query: query, category: category);

  /// Clears search and category, keeps the month (page 1).
  HistoryFilter cleared() => HistoryFilter(year: year, month: month);

  /// "Load more": one more page, everything else kept.
  HistoryFilter nextPage() => HistoryFilter(
    year: year,
    month: month,
    query: query,
    category: category,
    pages: pages + 1,
  );

  @override
  bool operator ==(Object other) =>
      other is HistoryFilter &&
      other.year == year &&
      other.month == month &&
      other.query == query &&
      other.category == category &&
      other.pages == pages;

  @override
  int get hashCode => Object.hash(year, month, query, category, pages);

  @override
  String toString() =>
      'HistoryFilter($year-$month, query: "$query", '
      'category: ${category?.name}, pages: $pages)';
}

/// One page of History results.
class ExpensePage {
  const ExpensePage({
    required this.items,
    required this.totalMatches,
    required this.hasMore,
  });

  /// The loaded items, newest first (pages 1..n together).
  final List<Expense> items;

  /// How many expenses match the filter in total.
  final int totalMatches;

  /// True when "load more" would show more items.
  final bool hasMore;

  bool get isEmpty => items.isEmpty;
}

/// One calendar month of expenses, prepared for fast filtering: duplicates
/// removed (first record wins), newest first, and each title and note
/// already normalized for search. Build it once per expense list and month
/// (the provider recomputes it only when the list or the month changes),
/// then call [filterMonth] for every search, category or page change.
class HistoryMonth {
  HistoryMonth._(this.year, this.month, this._items, this._searchText);

  /// Prepares [year]-[month] (local calendar month) from [expenses].
  factory HistoryMonth.of(List<Expense> expenses, int year, int month) {
    final items = [
      for (final expense in uniqueById(expenses))
        if (_inMonth(expense, year, month)) expense,
    ]..sort(newestFirst);
    return HistoryMonth._(year, month, List.unmodifiable(items), [
      for (final expense in items)
        (
          normalizeSearch(expense.title),
          expense.note == null ? null : normalizeSearch(expense.note!),
        ),
    ]);
  }

  final int year;
  final int month;

  /// The month's expenses, newest first.
  List<Expense> get items => _items;
  final List<Expense> _items;
  final List<(String title, String? note)> _searchText;
}

bool _inMonth(Expense expense, int year, int month) {
  final local = expense.date.toLocal();
  return local.year == year && local.month == month;
}

/// Applies [filter]'s search, category and pages to a prepared [prepared]
/// month. [filter]'s year and month must match [prepared] (asserted).
ExpensePage filterMonth(HistoryMonth prepared, HistoryFilter filter) {
  assert(
    prepared.year == filter.year && prepared.month == filter.month,
    'HistoryMonth ${prepared.year}-${prepared.month} used for '
    '${filter.year}-${filter.month}',
  );
  final needle = normalizeSearch(filter.query.trim());
  final category = filter.category;
  final List<Expense> matches;
  if (needle.isEmpty && category == null) {
    matches = prepared._items; // already sorted and unmodifiable
  } else {
    matches = <Expense>[];
    for (var i = 0; i < prepared._items.length; i++) {
      final expense = prepared._items[i];
      if (category != null && expense.category != category) continue;
      if (needle.isNotEmpty) {
        final (title, note) = prepared._searchText[i];
        if (!title.contains(needle) && !(note?.contains(needle) ?? false)) {
          continue;
        }
      }
      matches.add(expense);
    }
  }

  final shown = (filter.pages * historyPageSize).clamp(0, matches.length);
  return ExpensePage(
    items: List.unmodifiable(matches.take(shown)),
    totalMatches: matches.length,
    hasMore: shown < matches.length,
  );
}

/// Applies [filter] to [expenses] and returns the loaded pages.
/// Convenience for one-off use and tests; screens should keep a
/// [HistoryMonth] and call [filterMonth] so typing stays cheap.
ExpensePage filterExpenses(List<Expense> expenses, HistoryFilter filter) =>
    filterMonth(HistoryMonth.of(expenses, filter.year, filter.month), filter);

/// Expenses dated on the local day of [today], newest first. Duplicated IDs
/// are shown once. Used by Home's "today" list.
List<Expense> todayExpenses(List<Expense> expenses, DateTime today) {
  final result = [
    for (final expense in uniqueById(expenses))
      if (isSameDay(expense.date, today)) expense,
  ]..sort(newestFirst);
  return List.unmodifiable(result);
}

/// Newest date first; equal dates by ID, so the order never changes between
/// pages or rebuilds.
int newestFirst(Expense a, Expense b) {
  final byDate = b.date.compareTo(a.date);
  return byDate != 0 ? byDate : a.id.compareTo(b.id);
}

/// Lower case, Western digits, and one spelling for common Arabic letter
/// variants, so "قهوه" finds "قهوة" and "٣٥" finds "35".
String normalizeSearch(String text) =>
    normalizeDigits(text)
        .toLowerCase()
        .replaceAll(_alefVariants, 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll('ـ', ''); // tatweel

final RegExp _alefVariants = RegExp('[أإآ]'); // compiled once

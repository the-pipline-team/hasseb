// lib/core/utils/date_cycle_utils.dart
//
// Owner: P2 — Logic and Networking (task P2-T1)
// Used by: lib/logic/daily_limit.dart, P2 providers.
//
// An "allowance cycle" runs from one allowance day (inclusive) to the next
// allowance day (exclusive). Example with allowance day 1:
//   1 March 2028 → 31 March 2028 is one cycle (next one starts 1 April).
//
// PURE DART: no Flutter imports. "today" is always passed in, so tests can
// use a fixed date instead of the real clock.
//
// Every function first converts to the phone's LOCAL time with dateOnly(),
// the same way Expense.monthKeyFor does, so a purchase at 1 AM Cairo time
// is never counted on the previous day.

/// Local date with the time removed: 1 Mar 2028 14:30 → 1 Mar 2028 00:00.
DateTime dateOnly(DateTime value) {
  final local = value.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// The first day of the cycle that contains [today].
DateTime cycleStart(DateTime today, int allowanceDay) {
  final day = dateOnly(today);
  if (day.day >= allowanceDay) {
    return DateTime(day.year, day.month, allowanceDay);
  }
  // Allowance has not arrived yet this month, so the cycle began last month.
  // DateTime fixes month 0 automatically (month 0 of 2028 = December 2027).
  return DateTime(day.year, day.month - 1, allowanceDay);
}

/// The day the next allowance arrives (the first day of the next cycle).
DateTime nextAllowanceDate(DateTime today, int allowanceDay) {
  final start = cycleStart(today, allowanceDay);
  return DateTime(start.year, start.month + 1, allowanceDay);
}

/// Days left in the cycle, counting today. Always at least 1.
/// Example: today 1 March, next allowance 1 April → 31.
int daysLeftInCycle(DateTime today, int allowanceDay) {
  final next = nextAllowanceDate(today, allowanceDay);
  return _daysBetween(today, next);
}

/// True when [date] falls inside the cycle that contains [today].
bool isInCycle(DateTime date, DateTime today, int allowanceDay) {
  final day = dateOnly(date);
  return !day.isBefore(cycleStart(today, allowanceDay)) &&
      day.isBefore(nextAllowanceDate(today, allowanceDay));
}

/// True when [a] and [b] are the same calendar day.
bool isSameDay(DateTime a, DateTime b) => dateOnly(a) == dateOnly(b);

/// Whole days from [from] to [to]. Uses UTC dates so daylight-saving changes
/// (Egypt has summer time) can never turn a day into 23 or 25 hours.
int _daysBetween(DateTime from, DateTime to) {
  final f = dateOnly(from);
  final t = dateOnly(to);
  final a = DateTime.utc(f.year, f.month, f.day);
  final b = DateTime.utc(t.year, t.month, t.day);
  return b.difference(a).inDays;
}

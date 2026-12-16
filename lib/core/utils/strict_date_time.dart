// lib/core/utils/strict_date_time.dart
//
// Owner: P1 (Core and Data). Added by P2 for audit A5; used only by the
// model JSON readers.
//
// DateTime.tryParse ROLLS OVER impossible fields: "2026-11-45" becomes
// 15 December, "2028-02-30" becomes 1 March, "25:00" becomes the next day.
// For stored data that hides corruption and can invent a real-looking date
// (a cached rate dated 2026-11-45 looked like a fresh 15 December quote).
// This reader checks every calendar and clock field BEFORE parsing and
// rejects anything that would roll over.
//
// Accepted: what toIso8601String() writes, with or without milliseconds
// or microseconds, with "Z", a "+hh:mm"/"+hhmm" offset, or no zone (local):
//   2028-03-01T13:30:00.000      2026-12-15T00:02:31.000Z
//   2028-03-01T09:00:00Z         2028-03-01T09:00:00+02:00
//
// PURE DART.

final RegExp _iso = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.\d{1,6})?)?'
  r'(Z|[+-]\d{2}:?\d{2})?$',
);

/// Parses [text] as an ISO-8601 date-time, or returns `null` if the text is
/// not in the accepted format or any field is impossible (month 13, day 31
/// in April, 29 February outside a leap year, hour 24, minute 60, …).
DateTime? tryParseStrictDateTime(String text) {
  final m = _iso.firstMatch(text);
  if (m == null) return null;
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final day = int.parse(m.group(3)!);
  final hour = int.parse(m.group(4)!);
  final minute = int.parse(m.group(5)!);
  final second = int.parse(m.group(6) ?? '0');
  if (month < 1 || month > 12) return null;
  if (day < 1 || day > _daysInMonth(year, month)) return null;
  if (hour > 23 || minute > 59 || second > 59) return null;
  final zone = m.group(7);
  if (zone != null && zone != 'Z') {
    final digits = zone.replaceAll(':', '');
    final zh = int.parse(digits.substring(1, 3));
    final zm = int.parse(digits.substring(3, 5));
    if (zh > 14 || zm > 59) return null;
  }
  return DateTime.tryParse(text);
}

int _daysInMonth(int year, int month) => switch (month) {
  2 => (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) ? 29 : 28,
  4 || 6 || 9 || 11 => 30,
  _ => 31,
};

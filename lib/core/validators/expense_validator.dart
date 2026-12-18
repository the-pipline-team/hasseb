// lib/core/validators/expense_validator.dart
//
// Owner: P5 — Expenses and History
// Used by: TextFormField(validator: ...) on the Add/Edit screens.
//
// Pure Dart: returns `String?` (null = valid, otherwise a short message).
// No Flutter imports.

/// Validation limits shared by the expense form.
///
/// The allowance day range matches the app's monthly cycle rule (days 1–28 so
/// every month has the day). The amount ceiling matches the sanity limit used
/// by Quick Add (`maxQuickAddAmount` in lib/logic/quick_add_parser.dart). The
/// title/note ceilings are form-level limits; the Expense model only requires a
/// non-empty title and a positive amount.
final class ExpenseValidator {
  ExpenseValidator._();

  /// Earliest allowed allowance day of month (inclusive).
  static const int minAllowanceDay = 1;

  /// Latest allowed allowance day of month (inclusive). 28 exists in every month.
  static const int maxAllowanceDay = 28;

  /// Maximum title length.
  static const int maxTitleLength = 100;

  /// Maximum note length.
  static const int maxNoteLength = 500;

  /// Maximum amount (EGP). Beyond this the user should split the expense.
  static const double maxAmount = 1_000_000;

  /// Validates an expense title. Required (trimmed) and length-capped.
  static String? title(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return 'Title is required';
    if (text.length > maxTitleLength) {
      return 'Title must be at most $maxTitleLength characters';
    }
    return null;
  }

  /// Validates an expense amount. Required, numeric, greater than 0, at most
  /// 2 decimals, and below [maxAmount]. Accepts `.` as the decimal separator
  /// and Arabic-Indic digits (the project already normalizes them in
  /// `lib/logic/quick_add_parser.dart`).
  static String? amount(String? value) {
    if (value == null) return 'Amount is required';
    final text = _normalizeDigits(value.trim());
    if (text.isEmpty) return 'Amount is required';
    final parsed = double.tryParse(text);
    if (parsed == null || !parsed.isFinite) return 'Enter a valid amount';
    if (parsed <= 0) return 'Enter an amount greater than 0';
    if (_decimalPlaces(text) > 2) return 'Use at most 2 decimal places';
    if (parsed > maxAmount) return 'Amount is too large';
    return null;
  }

  /// Parses [value] into an amount, or `null` when it is empty or not a number.
  ///
  /// Screens use this so they do not duplicate parsing logic. Returns the
  /// parsed value (which may be negative); callers check the sign themselves.
  static double? parseAmount(String? value) {
    if (value == null) return null;
    final text = _normalizeDigits(value.trim());
    if (text.isEmpty) return null;
    final parsed = double.tryParse(text);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  /// Validates a monthly budget. Required, numeric, greater than 0, at most
  /// 2 decimals, and below [maxAmount].
  static String? monthlyBudget(String? value) {
    if (value == null) return 'Budget is required';
    final text = _normalizeDigits(value.trim());
    if (text.isEmpty) return 'Budget is required';
    final parsed = double.tryParse(text);
    if (parsed == null || !parsed.isFinite) return 'Enter a valid budget';
    if (parsed <= 0) return 'Enter a budget greater than 0';
    if (_decimalPlaces(text) > 2) return 'Use at most 2 decimal places';
    if (parsed > maxAmount) return 'Budget is too large';
    return null;
  }

  /// Validates the allowance day of month. Required integer between
  /// [minAllowanceDay] and [maxAllowanceDay] (inclusive).
  static String? allowanceDay(String? value) {
    if (value == null) return 'Day is required';
    final text = _normalizeDigits(value.trim());
    if (text.isEmpty) return 'Day is required';
    final parsed = int.tryParse(text);
    if (parsed == null) return 'Enter a whole day';
    if (parsed < minAllowanceDay || parsed > maxAllowanceDay) {
      return 'Day must be between $minAllowanceDay and $maxAllowanceDay';
    }
    return null;
  }

  /// Validates an optional note. Length-capped only; empty is valid.
  static String? note(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null;
    if (text.length > maxNoteLength) {
      return 'Note must be at most $maxNoteLength characters';
    }
    return null;
  }

  /// Converts Arabic-Indic (`٠-٩`), Persian (`۰-۹`) digits to `0-9`, and the
  /// Arabic decimal separator (`٫`) to `.`.
  static String _normalizeDigits(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune >= 0x0660 && rune <= 0x0669) {
        buffer.writeCharCode(0x30 + rune - 0x0660);
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buffer.writeCharCode(0x30 + rune - 0x06F0);
      } else if (rune == 0x066B) {
        buffer.writeCharCode(0x2E);
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  /// Counts digits after the decimal point in [text]. Returns 0 when there is
  /// no dot. Used to enforce the 2-decimal limit on the typed text (avoiding
  /// floating-point rounding surprises).
  static int _decimalPlaces(String text) {
    final dot = text.indexOf('.');
    if (dot < 0) return 0;
    return text.length - dot - 1;
  }
}

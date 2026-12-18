// lib/models/expense.dart
//
// Owner: P1 — Core and Data (task P1-T1)
// Consumers: everyone. P2 calculates with it, P4/P5 create it, P5/P6 display it.
//
// One saved expense, including its permanent currency-conversion snapshot.
//
// CONTRACT (TASKS.md, P1 section):
//   id, title, amount, currencyCode, exchangeRate, amountInEgp,
//   exchangeRateTimestamp, category, wallet, date, nullable note.
//
// KEY RULES:
// 1. `amountInEgp` is the ONLY value used for budgets, totals and statistics.
// 2. EGP expenses always have exchangeRate == 1 and amountInEgp == amount.
// 3. The snapshot (amount, currencyCode, exchangeRate, amountInEgp,
//    exchangeRateTimestamp) is frozen when the expense is saved. Old expenses
//    are never recalculated when rates change.
// 4. `date` (when the purchase happened) and `exchangeRateTimestamp` (when the
//    rate was quoted) are different things and must not be mixed up.
//
// NEED/WANT: `isNeed` is NOT included. The team has not yet chosen Option A
// in the Day 1 meeting, so this file follows Option B (deferred). If the
// team picks Option A, add one field `final bool isNeed;` here, plus it in
// the constructor, copyWith, toJson ('isNeed'), fromJson (default `true`
// when the key is missing, so older saved data still loads), ==, and hashCode.
//
// PURE DART — no Flutter imports.

import '../core/constants/app_constants.dart';
import '../core/utils/strict_date_time.dart';
import '../enums/category.dart';
import '../enums/wallet.dart';
import 'currency_rate.dart';

/// An immutable expense record.
///
/// "Immutable" means every field is `final`. To change an expense you create
/// a new copy with [copyWith]; you never edit an object in place. This makes
/// Riverpod notice changes reliably and prevents one screen from silently
/// altering data another screen is showing.
class Expense {
  /// The base currency of the app.
  static const String egpCode = AppConstants.baseCurrencyCode;

  /// Creates an expense and checks every rule of the contract.
  ///
  /// Throws [ArgumentError] if any value breaks the rules (empty title,
  /// non-positive amount, EGP with a rate other than 1, and so on).
  /// Form validation (P5-T1) should catch user mistakes first; these checks
  /// are the final safety net so a broken record can never be stored.
  Expense({
    required this.id,
    required String title,
    required this.amount,
    required String currencyCode,
    required this.exchangeRate,
    required this.amountInEgp,
    required this.exchangeRateTimestamp,
    required this.category,
    required this.wallet,
    required this.date,
    String? note,
  }) : title = title.trim(),
       currencyCode = currencyCode.trim().toUpperCase(),
       // An empty note is stored as null, so "no note" has one meaning.
       note = (note == null || note.trim().isEmpty) ? null : note.trim() {
    _validate();
  }

  /// Convenience constructor for an ordinary Egyptian-pound expense.
  ///
  /// Sets currencyCode = EGP, exchangeRate = 1 and amountInEgp = amount.
  /// [savedAt] becomes the exchange-rate timestamp; for EGP there is no
  /// external quote, so the moment of saving is the honest value.
  /// This path never calls the currency service, so it works offline.
  factory Expense.egp({
    required String id,
    required String title,
    required double amount,
    required ExpenseCategory category,
    required Wallet wallet,
    required DateTime date,
    required DateTime savedAt,
    String? note,
  }) {
    return Expense(
      id: id,
      title: title,
      amount: amount,
      currencyCode: egpCode,
      exchangeRate: 1,
      // EGP is not converted, so the EGP amount is exactly the typed amount.
      amountInEgp: amount,
      exchangeRateTimestamp: savedAt,
      category: category,
      wallet: wallet,
      date: date,
      note: note,
    );
  }

  /// Convenience constructor for a foreign-currency expense.
  ///
  /// The caller must pass a real [CurrencyRate] (live or cached). The rate and
  /// its timestamp are copied into the expense and never change afterwards.
  /// There is intentionally no way to build a foreign expense without a rate.
  factory Expense.foreign({
    required String id,
    required String title,
    required double amount,
    required CurrencyRate rate,
    required ExpenseCategory category,
    required Wallet wallet,
    required DateTime date,
    String? note,
  }) {
    return Expense(
      id: id,
      title: title,
      amount: amount,
      currencyCode: rate.currencyCode,
      exchangeRate: rate.rate,
      amountInEgp: rate.toEgp(amount),
      exchangeRateTimestamp: rate.timestamp,
      category: category,
      wallet: wallet,
      date: date,
      note: note,
    );
  }

  /// Unique, stable ID. It never changes, even when the expense is edited or
  /// moved to another month, and is used for routes (`/expenses/:id`) and
  /// list keys.
  final String id;

  /// Short description, e.g. "Lunch". Never empty.
  final String title;

  /// The amount in the ORIGINAL currency, as the user typed it.
  final double amount;

  /// ISO 4217 code of the original currency, e.g. `EGP` or `USD`.
  final String currencyCode;

  /// EGP per 1 unit of [currencyCode] at save time. Exactly 1 for EGP.
  final double exchangeRate;

  /// The converted value in EGP. The ONLY value used in calculations.
  final double amountInEgp;

  /// When the applied rate was quoted (from the API or cache).
  final DateTime exchangeRateTimestamp;

  /// Spending category.
  final ExpenseCategory category;

  /// Payment source.
  final Wallet wallet;

  /// When the purchase happened. Decides which day, allowance cycle and
  /// calendar month (`expenses_YYYY_MM`) the expense belongs to.
  final DateTime date;

  /// Optional free text. `null` when there is no note.
  final String? note;

  /// True when the expense was paid in Egyptian pounds.
  bool get isEgp => currencyCode == egpCode;

  /// Checks the contract rules. Called by the constructor.
  void _validate() {
    if (id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'Must not be empty');
    }
    if (title.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Must not be empty');
    }
    if (!amount.isFinite || amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be greater than 0');
    }
    if (!CurrencyRate.isValidCurrencyCode(currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Must be a 3-letter code',
      );
    }
    if (!exchangeRate.isFinite || exchangeRate <= 0) {
      throw ArgumentError.value(
        exchangeRate,
        'exchangeRate',
        'Must be greater than 0',
      );
    }
    if (!amountInEgp.isFinite || amountInEgp <= 0) {
      throw ArgumentError.value(
        amountInEgp,
        'amountInEgp',
        'Must be greater than 0',
      );
    }
    // Rule 2: an EGP expense is never "converted".
    if (isEgp && exchangeRate != 1) {
      throw ArgumentError.value(
        exchangeRate,
        'exchangeRate',
        'EGP expenses must use rate 1',
      );
    }
    if (isEgp && amountInEgp != amount) {
      throw ArgumentError.value(
        amountInEgp,
        'amountInEgp',
        'EGP expenses must equal amount',
      );
    }
    // Note: we deliberately do NOT recompute amount * exchangeRate and
    // compare it with amountInEgp. The stored snapshot is the source of
    // truth (rule 3), and comparing floating-point values could reject a
    // legitimate record because of tiny rounding differences.
  }

  /// Returns a copy with some fields replaced.
  ///
  /// IMPORTANT FOR P5: copyWith does NOT recalculate the conversion. If you
  /// change [amount] or [currencyCode], you must also pass a new
  /// [exchangeRate], [amountInEgp] and [exchangeRateTimestamp] from a fresh
  /// quote (or use [withNewSnapshot]). Editing only title/note/category/
  /// wallet/date keeps the original snapshot, which is the required behaviour.
  ///
  /// Because `note` is nullable, passing `note: null` cannot mean "remove the
  /// note" (it means "keep the old note"). Use `clearNote: true` to remove it.
  Expense copyWith({
    String? title,
    double? amount,
    String? currencyCode,
    double? exchangeRate,
    double? amountInEgp,
    DateTime? exchangeRateTimestamp,
    ExpenseCategory? category,
    Wallet? wallet,
    DateTime? date,
    String? note,
    bool clearNote = false,
  }) {
    return Expense(
      id: id, // The ID can never be changed by copyWith.
      title: title ?? this.title,
      amount: amount ?? this.amount,
      currencyCode: currencyCode ?? this.currencyCode,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      amountInEgp: amountInEgp ?? this.amountInEgp,
      exchangeRateTimestamp:
          exchangeRateTimestamp ?? this.exchangeRateTimestamp,
      category: category ?? this.category,
      wallet: wallet ?? this.wallet,
      date: date ?? this.date,
      note: clearNote ? null : (note ?? this.note),
    );
  }

  /// Returns a copy with a new amount and/or currency AND a fresh conversion
  /// snapshot. This is the safe way for P5 to change money fields on edit.
  ///
  /// - For EGP, pass [rate] as null; the rate becomes 1 and [savedAt] is the
  ///   timestamp.
  /// - For a foreign currency, [rate] is required and its currency must match.
  Expense withNewSnapshot({
    required double amount,
    CurrencyRate? rate,
    DateTime? savedAt,
  }) {
    if (rate == null) {
      if (savedAt == null) {
        throw ArgumentError('savedAt is required for an EGP snapshot');
      }
      return copyWith(
        amount: amount,
        currencyCode: egpCode,
        exchangeRate: 1,
        amountInEgp: amount,
        exchangeRateTimestamp: savedAt,
      );
    }
    return copyWith(
      amount: amount,
      currencyCode: rate.currencyCode,
      exchangeRate: rate.rate,
      amountInEgp: rate.toEgp(amount),
      exchangeRateTimestamp: rate.timestamp,
    );
  }

  /// Reads an expense from stored JSON.
  ///
  /// - Missing or wrongly typed required fields → [FormatException].
  /// - Values that break the contract (e.g. negative amount) → [FormatException].
  /// - Missing/null/non-string category or wallet → [FormatException]
  ///   (they are required fields).
  /// - Unknown but non-empty category/wallet strings → fall back to
  ///   `other` / `cash` instead of failing, so the expense is still shown.
  ///
  /// P1-T2 storage catches FormatException per record, so one broken expense
  /// never erases the other expenses in the same month.
  factory Expense.fromJson(Map<String, dynamic> json) {
    try {
      return Expense(
        id: _readString(json, 'id'),
        title: _readString(json, 'title'),
        amount: _readDouble(json, 'amount'),
        currencyCode: _readString(json, 'currencyCode'),
        exchangeRate: _readDouble(json, 'exchangeRate'),
        amountInEgp: _readDouble(json, 'amountInEgp'),
        exchangeRateTimestamp: _readDateTime(json, 'exchangeRateTimestamp'),
        category: ExpenseCategory.fromJson(json['category']),
        wallet: Wallet.fromJson(json['wallet']),
        date: _readDateTime(json, 'date'),
        note: _readOptionalString(json, 'note'),
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid Expense: ${error.message}', json);
    }
  }

  /// Writes the expense as JSON.
  ///
  /// - `date` is stored as LOCAL time without a time-zone suffix, because the
  ///   purchase date is a calendar concept ("1 March"), and the app groups by
  ///   the user's local day and month.
  /// - `exchangeRateTimestamp` is stored in UTC, because it is an exact moment
  ///   reported by an API.
  /// - `note` is always written (as null when empty), so the key set is stable.
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'amount': amount,
    'currencyCode': currencyCode,
    'exchangeRate': exchangeRate,
    'amountInEgp': amountInEgp,
    'exchangeRateTimestamp': exchangeRateTimestamp.toUtc().toIso8601String(),
    'category': category.toJson(),
    'wallet': wallet.toJson(),
    'date': date.toLocal().toIso8601String(),
    'note': note,
  };

  /// The storage key of the month this expense belongs to, e.g.
  /// `expenses_2028_03`. Used by P1-T2/T4 for monthly persistence and
  /// cross-month moves.
  String get monthKey => monthKeyFor(date);

  /// Builds the `expenses_YYYY_MM` key for any date.
  static String monthKeyFor(DateTime date) {
    final local = date.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    return '${AppConstants.expensesKeyPrefix}${local.year}_$month';
  }

  // Value equality over every field. Two expenses with the same ID but a
  // different title are NOT equal, so Riverpod rebuilds after an edit.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Expense &&
          other.id == id &&
          other.title == title &&
          other.amount == amount &&
          other.currencyCode == currencyCode &&
          other.exchangeRate == exchangeRate &&
          other.amountInEgp == amountInEgp &&
          other.exchangeRateTimestamp.isAtSameMomentAs(exchangeRateTimestamp) &&
          other.category == category &&
          other.wallet == wallet &&
          other.date.isAtSameMomentAs(date) &&
          other.note == note;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    amount,
    currencyCode,
    exchangeRate,
    amountInEgp,
    exchangeRateTimestamp.microsecondsSinceEpoch,
    category,
    wallet,
    date.microsecondsSinceEpoch,
    note,
  );

  @override
  String toString() =>
      'Expense($id, "$title", $amount $currencyCode = $amountInEgp EGP, '
      '${category.jsonValue}, ${date.toIso8601String()})';
}

// ---------------------------------------------------------------------------
// Private JSON readers (the leading `_` makes them visible only in this file).
//
// `jsonDecode` returns `Map<String, dynamic>`, so a field could be an int,
// double, String, null or anything else. Casting blindly
// (`json['amount'] as double`) crashes with an unclear TypeError and even
// fails on whole numbers (JSON `35` decodes to the int 35, not 35.0).
// Each reader returns the correct type or throws a FormatException that
// names the bad field. P1-T2 storage catches FormatException per record, so
// one broken expense never erases the rest of its month.
// ---------------------------------------------------------------------------

/// Reads a required, non-empty string.
String _readString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('Field "$key" must be a non-empty string', value);
}

/// Reads an optional string. Empty or whitespace-only text becomes `null`.
String? _readOptionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String) return value.trim().isEmpty ? null : value;
  throw FormatException('Field "$key" must be a string or null', value);
}

/// Reads a required number as a double. Accepts JSON ints (`35`) and
/// doubles (`35.5`); rejects NaN and Infinity.
double _readDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('Field "$key" must be a finite number', value);
}

/// Reads a required ISO-8601 date-time string, e.g. `2028-03-01T13:30:00.000`.
DateTime _readDateTime(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String) {
    // Strict: an impossible date like 2026-11-45 is rejected, not rolled
    // over into a real-looking one (audit A5).
    final parsed = tryParseStrictDateTime(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('Field "$key" must be an ISO-8601 date-time', value);
}

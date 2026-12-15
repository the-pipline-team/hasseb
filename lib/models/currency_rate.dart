// lib/models/currency_rate.dart
//
// Owner: P1 — Core and Data (task P1-T1)
// Consumers: P2 (currency service/provider), P5 (Add/Edit), P6 (Settings).
//
// A real exchange-rate quote: how many Egyptian pounds one unit of a foreign
// currency costs, and when that quote was produced.
//
// RULES FROM TASKS.md / README.md:
// - Rate direction is "EGP per 1 unit" of the foreign currency.
//   Example: USD rate 48.5 means 1 USD = 48.5 EGP.
// - The timestamp must come from the real API response or the cache, never
//   from DateTime.now() as a guess. This model cannot enforce where the
//   timestamp came from, so P2 is responsible for passing the real one.
// - This JSON shape is OUR cache format (written by P1-T2 storage).
//   Mapping the external API's JSON is P2's job; if P2 needs an extra
//   factory such as `CurrencyRate.fromApiJson`, P2 proposes it to P1.
//
// PURE DART — no Flutter imports.

import '../core/utils/strict_date_time.dart';

/// One immutable exchange-rate quote.
class CurrencyRate {
  /// Creates a quote. Throws [ArgumentError] for impossible values so a bad
  /// rate can never be snapshotted into an expense.
  CurrencyRate({
    required String currencyCode,
    required this.rate,
    required this.timestamp,
  }) : currencyCode = currencyCode.trim().toUpperCase() {
    if (!isValidCurrencyCode(this.currencyCode)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Must be a 3-letter ISO 4217 code such as USD',
      );
    }
    if (!rate.isFinite || rate <= 0) {
      throw ArgumentError.value(rate, 'rate', 'Must be a positive number');
    }
  }

  /// The foreign currency this quote is for, e.g. `USD`. Always uppercase.
  final String currencyCode;

  /// EGP per 1 unit of [currencyCode]. Always greater than zero.
  final double rate;

  /// When the quote was published by the API (or stored in the cache).
  final DateTime timestamp;

  /// Returns true for a 3-letter uppercase code like `EGP` or `USD`.
  static bool isValidCurrencyCode(String code) =>
      RegExp(r'^[A-Z]{3}$').hasMatch(code);

  /// Converts an amount in [currencyCode] into EGP using this rate,
  /// rounded to 2 decimal places (piastres).
  ///
  /// P5 uses this when building the expense snapshot so every screen agrees
  /// on the rounding.
  double toEgp(double amount) => roundMoney(amount * rate);

  /// Rounds a money value to 2 decimal places.
  static double roundMoney(double value) => (value * 100).roundToDouble() / 100;

  /// Reads a quote from our cache JSON. Throws [FormatException] if a field
  /// is missing or has the wrong type, or if the values are impossible.
  factory CurrencyRate.fromJson(Map<String, dynamic> json) {
    try {
      return CurrencyRate(
        currencyCode: _readString(json, 'currencyCode'),
        rate: _readDouble(json, 'rate'),
        timestamp: _readDateTime(json, 'timestamp'),
      );
    } on ArgumentError catch (error) {
      // Turn constructor validation errors into the same FormatException type
      // that the field readers throw, so storage has one error to catch.
      throw FormatException('Invalid CurrencyRate: ${error.message}', json);
    }
  }

  /// Writes the quote as JSON. Timestamps are stored in UTC so the value is
  /// the same whatever the phone's time zone.
  Map<String, dynamic> toJson() => {
    'currencyCode': currencyCode,
    'rate': rate,
    'timestamp': timestamp.toUtc().toIso8601String(),
  };

  // Value equality: two quotes are equal when all fields match. This makes
  // tests and Riverpod change detection behave predictably.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CurrencyRate &&
          other.currencyCode == currencyCode &&
          other.rate == rate &&
          other.timestamp.isAtSameMomentAs(timestamp);

  @override
  int get hashCode =>
      Object.hash(currencyCode, rate, timestamp.microsecondsSinceEpoch);

  @override
  String toString() =>
      'CurrencyRate($currencyCode, rate: $rate, timestamp: $timestamp)';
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

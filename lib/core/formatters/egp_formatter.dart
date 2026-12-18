// lib/core/formatters/egp_formatter.dart
//
// Owner: P3 — Design and Navigation
// Used by: every screen that shows money.
//
// Pure Dart: formats money strings. No Flutter imports.

import 'package:intl/intl.dart';

/// Formats money with a currency prefix, thousands separators and decimals.
///
/// All formatting uses the `en_US` locale so thousands are separated by commas
/// and decimals by dots, e.g. `EGP 1,550.00`. Negative values get a leading
/// minus before the prefix, e.g. `-EGP 20.00`.
final class EgpFormatter {
  EgpFormatter._();

  /// Prefix for Egyptian pounds, e.g. `EGP 12.50`.
  static const String egpPrefix = 'EGP ';

  /// Pattern with thousands separators and exactly 2 decimal places.
  static const String _moneyPattern = '#,##0.00';

  /// Pattern with thousands separators and no decimals (for tight spaces).
  static const String _compactPattern = '#,##0';

  /// Shared `EGP` formatter, compiled once (not on every keystroke).
  static final NumberFormat _egpFormat = NumberFormat(_moneyPattern, 'en_US');

  /// Shared compact `EGP` formatter (no decimals), compiled once.
  static final NumberFormat _compactFormat = NumberFormat(
    _compactPattern,
    'en_US',
  );

  /// Shared short timestamp formatter for exchange rates and receipts.
  static final DateFormat _rateTimestampFormat = DateFormat(
    'MMM d, HH:mm',
    'en_US',
  );

  /// Formats [amount] as EGP with 2 decimals, e.g. `EGP 1,550.00`.
  static String egp(double amount) => _format(amount, egpPrefix, _egpFormat);

  /// Formats [amount] with [currencyCode] as the prefix, e.g. `USD 12.00`.
  static String money(double amount, String currencyCode) =>
      _format(amount, '${currencyCode.toUpperCase()} ', _egpFormat);

  /// Formats [amount] as EGP with no decimals, e.g. `EGP 1,550`, for tight spaces.
  static String compact(double amount) =>
      _format(amount, egpPrefix, _compactFormat);

  /// Formats an exchange [rate] to 2 decimal places, or `'—'` if non-positive
  /// or non-finite.
  static String formatRate(double rate) {
    if (!rate.isFinite || rate <= 0) return '—';
    return rate.toStringAsFixed(2);
  }

  /// Formats a rate or receipt [timestamp] in local time, e.g. `Dec 18, 10:30`.
  static String formatRateTimestamp(DateTime timestamp) =>
      _rateTimestampFormat.format(timestamp.toLocal());

  /// Applies [prefix] to the absolute value of [amount], adding a leading
  /// minus when [amount] is negative so the result is `-EGP 20.00` rather
  /// than `EGP -20.00`.
  static String _format(double amount, String prefix, NumberFormat format) {
    final sign = amount.isNegative ? '-' : '';
    return '$sign$prefix${format.format(amount.abs())}';
  }
}

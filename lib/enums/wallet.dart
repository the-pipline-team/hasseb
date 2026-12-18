// lib/enums/wallet.dart
//
// Owner: P1 — Core and Data (task P1-T1)
//
// Where the money for an expense came from. PURE DART — no Flutter imports.

/// The payment source of an expense.
///
/// [jsonValue] is the stable string stored on the device; [label] and
/// [arabicLabel] are for display.
enum Wallet {
  cash('cash', 'Cash', 'كاش'),
  card('card', 'Bank Card', 'كارت بنك'),

  /// Mobile wallets such as Vodafone Cash or InstaPay.
  mobileWallet('mobile_wallet', 'Mobile Wallet', 'محفظة موبايل');

  const Wallet(this.jsonValue, this.label, this.arabicLabel);

  /// The exact string stored in JSON. Never change an existing value.
  final String jsonValue;

  /// English name for display.
  final String label;

  /// Arabic name for display.
  final String arabicLabel;

  /// The wallet used when nothing else is known. Most student spending
  /// is in cash, so cash is the default and the fallback.
  static const Wallet defaultWallet = Wallet.cash;

  /// Converts the enum to its stored JSON form.
  String toJson() => jsonValue;

  /// Returns the matching wallet, or `null` if [value] is unknown.
  static Wallet? tryParse(Object? value) {
    if (value is! String) return null;
    for (final wallet in Wallet.values) {
      if (wallet.jsonValue == value) return wallet;
    }
    return null;
  }

  /// Reads a wallet from JSON.
  ///
  /// - Missing, `null`, empty or non-string value → throws [FormatException],
  ///   because `wallet` is a REQUIRED field.
  /// - A non-empty but unknown string → falls back to [defaultWallet], so one
  ///   unrecognised value does not discard the whole expense.
  static Wallet fromJson(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
        'Field "wallet" is required and must be a string',
        value,
      );
    }
    return tryParse(value) ?? defaultWallet;
  }
}

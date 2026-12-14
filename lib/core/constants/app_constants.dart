// lib/core/constants/app_constants.dart
//
// Owner: P1 — Core and Data (task P1-T2)
//
// App-wide constants, mainly the SharedPreferences keys. Keeping every key
// in ONE place means nobody can misspell a key in another file and
// accidentally create a second, empty copy of the data.
//
// Teammates who need a new shared constant propose it to P1.
// PURE DART — no Flutter imports.

/// Shared constants. `abstract final` means this class can't be created or
/// extended; it is only a namespace: `AppConstants.settingsKey`.
abstract final class AppConstants {
  /// The base currency. Every budget and total is in EGP.
  static const String baseCurrencyCode = 'EGP';

  // ---------------------------------------------------------------------------
  // SharedPreferences keys
  // ---------------------------------------------------------------------------

  /// Holds the JSON of [AppSettings].
  static const String settingsKey = 'settings';

  /// Start of every monthly expense key, e.g. `expenses_2028_03`.
  /// Must match `Expense.monthKeyFor` in lib/models/expense.dart.
  static const String expensesKeyPrefix = 'expenses_';

  /// Matches a valid monthly key: `expenses_` + 4-digit year + `_` + 01–12.
  /// Used to find all stored months and to reject invalid keys.
  static final RegExp expensesKeyPattern = RegExp(
    r'^expenses_(\d{4})_(0[1-9]|1[0-2])$',
  );

  /// Holds cached exchange rates as `{ "USD": {CurrencyRate JSON}, ... }`.
  /// Written only through StorageService; P2 calls its cache methods.
  static const String currencyCacheKey = 'currency_rates';

  /// Temporary "journal" used while several months are written together
  /// (a cross-month edit). See StorageService.saveMonths.
  static const String pendingWriteKey = 'pending_write';

  /// Prefix for safety copies of unreadable data, e.g. `backup_settings`.
  static const String backupKeyPrefix = 'backup_';
}

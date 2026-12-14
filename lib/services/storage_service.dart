// lib/services/storage_service.dart
//
// Owner: P1 — Core and Data (task P1-T2)
// Used by: P1 providers (P1-T3/T4/T5) and P2's currency service (cache only).
// Pages must NEVER use SharedPreferences directly; they go through providers,
// and providers go through this service.
//
// WHAT IS STORED (all values are JSON strings):
//
//   settings            → AppSettings JSON
//   expenses_2028_03    → [Expense JSON, Expense JSON, ...]  (one key per month)
//   currency_rates      → { "USD": CurrencyRate JSON, ... }
//   pending_write       → temporary journal during multi-month writes
//   backup_<key>        → untouched copy of data that could not be read
//
// WHY ONE KEY PER MONTH:
// Adding an expense only rewrites that month, not the user's whole history.
// That is faster, and a problem in one month can never damage another month.
//
// ERROR POLICY:
// - Missing data is normal (first launch) → return defaults, no warning.
// - Unreadable data → keep a backup copy, load whatever is still valid, and
//   report a warning. Never crash startup, never silently drop other months.
// - A failed write → throw AppException(storageWrite) so the provider can
//   show an error and keep the old state.

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exception.dart';
import '../models/app_settings.dart';
import '../models/currency_rate.dart';
import '../models/expense.dart';

/// The result of a load: the [value] that could be read, plus [warnings]
/// about anything that had to be skipped or reset.
///
/// Warnings are not fatal. The initial-load provider (P1-T3) can log them
/// or show a one-time notice such as "Some damaged data was skipped".
class StorageResult<T> {
  const StorageResult(this.value, [this.warnings = const []]);

  final T value;
  final List<AppException> warnings;

  bool get hasWarnings => warnings.isNotEmpty;
}

/// Reads and writes all app data on the device.
class StorageService {
  /// Creates a service around an existing SharedPreferences instance.
  /// Most code should use [create] instead; tests may use either.
  StorageService(this._prefs);

  final SharedPreferences _prefs;

  /// Opens device storage and finishes any interrupted multi-month write.
  ///
  /// Throws [AppException] with [AppErrorCode.storageRead] if storage cannot
  /// be opened. P1-T3's startup provider turns that into a Retry screen.
  static Future<StorageService> create() async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (error, stackTrace) {
      throw AppException(
        AppErrorCode.storageRead,
        'Could not open SharedPreferences',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    final service = StorageService(prefs);
    await service.recoverPendingWrite();
    return service;
  }

  // ===========================================================================
  // Settings
  // ===========================================================================

  /// Loads the user's settings.
  ///
  /// - No saved settings (first launch) → [AppSettings.initial], no warning.
  /// - Unreadable settings → backup kept, [AppSettings.initial] returned with
  ///   a warning. The user will see onboarding again; expenses are untouched.
  Future<StorageResult<AppSettings>> loadSettings() async {
    const key = AppConstants.settingsKey;
    if (!_prefs.containsKey(key)) {
      return StorageResult(AppSettings.initial());
    }
    try {
      final decoded = jsonDecode(_prefs.getString(key)!);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Settings must be a JSON object');
      }
      return StorageResult(AppSettings.fromJson(decoded));
    } catch (error, stackTrace) {
      // `catch` without `on` also catches the TypeError thrown by getString
      // when the key holds a non-string value (e.g. an int).
      await _backup(key);
      return StorageResult(AppSettings.initial(), [
        AppException(
          AppErrorCode.corruptData,
          'Saved settings were unreadable and were reset '
          '(backup kept in ${AppConstants.backupKeyPrefix}$key)',
          cause: error,
          stackTrace: stackTrace,
        ),
      ]);
    }
  }

  /// Saves the settings. Throws [AppException] (storageWrite) on failure.
  Future<void> saveSettings(AppSettings settings) =>
      _writeString(AppConstants.settingsKey, jsonEncode(settings.toJson()));

  // ===========================================================================
  // Expenses
  // ===========================================================================

  /// All month keys that currently hold expenses, oldest first,
  /// e.g. `[expenses_2028_02, expenses_2028_03]`.
  List<String> storedMonthKeys() =>
      _prefs.getKeys().where(AppConstants.expensesKeyPattern.hasMatch).toList()
        ..sort();

  /// Loads one month.
  ///
  /// Each expense is read separately, so one broken record is skipped while
  /// the others in the same month still load. If anything is skipped, the
  /// month's original text is backed up first.
  Future<StorageResult<List<Expense>>> loadMonth(String monthKey) async {
    _checkMonthKey(monthKey);
    if (!_prefs.containsKey(monthKey)) {
      return StorageResult(<Expense>[]);
    }

    // Step 1: read the month as a JSON list.
    final List<dynamic> records;
    try {
      final decoded = jsonDecode(_prefs.getString(monthKey)!);
      if (decoded is! List) {
        throw const FormatException('A month must be a JSON list');
      }
      records = decoded;
    } catch (error, stackTrace) {
      // The whole month is unreadable. Back it up and return nothing for
      // this month only; other months are loaded separately and unaffected.
      await _backup(monthKey);
      return StorageResult(<Expense>[], [
        AppException(
          AppErrorCode.corruptData,
          '$monthKey could not be read (backup kept)',
          cause: error,
          stackTrace: stackTrace,
        ),
      ]);
    }

    // Step 2: turn each record into an Expense, skipping broken ones.
    final expenses = <Expense>[];
    final seenIds = <String>{};
    var skipped = 0;
    Object? firstError;
    for (final record in records) {
      try {
        if (record is! Map<String, dynamic>) {
          throw FormatException('An expense must be a JSON object', record);
        }
        final expense = Expense.fromJson(record);
        // The same ID twice in one month: keep the first copy only.
        if (seenIds.add(expense.id)) {
          expenses.add(expense);
        } else {
          skipped++;
          firstError ??= 'Duplicate expense ID ${expense.id}';
        }
      } catch (error) {
        skipped++;
        firstError ??= error;
      }
    }

    if (skipped == 0) return StorageResult(expenses);

    await _backup(monthKey);
    return StorageResult(expenses, [
      AppException(
        AppErrorCode.corruptData,
        '$skipped record(s) in $monthKey were skipped (backup kept)',
        cause: firstError,
      ),
    ]);
  }

  /// Loads every stored month, newest expense first.
  ///
  /// An ID found in two months (possible only after a crash in very old
  /// data) is kept once and reported as a warning, so "reloading returns
  /// the original expense ID once" always holds.
  Future<StorageResult<List<Expense>>> loadAllExpenses() async {
    final all = <Expense>[];
    final warnings = <AppException>[];
    final seenIds = <String>{};
    var duplicates = 0;

    for (final key in storedMonthKeys()) {
      final month = await loadMonth(key);
      warnings.addAll(month.warnings);
      for (final expense in month.value) {
        if (seenIds.add(expense.id)) {
          all.add(expense);
        } else {
          duplicates++;
        }
      }
    }

    if (duplicates > 0) {
      warnings.add(
        AppException(
          AppErrorCode.corruptData,
          '$duplicates expense ID(s) were stored in more than one month',
        ),
      );
    }

    // Newest purchase first; ties broken by ID so the order is stable.
    all.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
    return StorageResult(all, warnings);
  }

  /// Replaces the full contents of ONE month.
  ///
  /// Pass the complete list for that month (not just the new expense).
  /// An empty list removes the key. Other months are not touched.
  Future<void> saveMonth(String monthKey, List<Expense> expenses) =>
      saveMonths({monthKey: expenses});

  /// Replaces the full contents of SEVERAL months together.
  ///
  /// P1-T4 uses this for a cross-month edit: the expense is removed from the
  /// old month and added to the new month in one call, e.g.
  /// `{expenses_2028_03: [...without Lunch], expenses_2028_02: [...with Lunch]}`.
  ///
  /// HOW IT STAYS SAFE:
  /// SharedPreferences writes one key at a time. If the app were killed
  /// between two writes, the expense could end up in both months or in
  /// neither. To prevent that:
  ///   1. Write every new month value into a "journal" key first.
  ///   2. Write the real month keys.
  ///   3. Delete the journal.
  /// If the app dies during step 2, the journal still exists, and
  /// [recoverPendingWrite] finishes the job on the next start.
  ///
  /// Throws [AppException] (invalidData) if an expense is in the wrong month
  /// or an ID appears twice, and (storageWrite) if saving fails.
  Future<void> saveMonths(Map<String, List<Expense>> months) async {
    if (months.isEmpty) return;
    _checkBatch(months);

    // Convert to plain JSON once; the same data goes to journal and months.
    final encoded = <String, List<Map<String, dynamic>>>{
      for (final entry in months.entries)
        entry.key: [for (final expense in entry.value) expense.toJson()],
    };

    // A single month is one write, which is already all-or-nothing.
    if (encoded.length == 1) {
      final entry = encoded.entries.single;
      await _writeMonthJson(entry.key, entry.value);
      return;
    }

    await _writeString(AppConstants.pendingWriteKey, jsonEncode(encoded));
    for (final entry in encoded.entries) {
      await _writeMonthJson(entry.key, entry.value);
    }
    await _remove(AppConstants.pendingWriteKey);
  }

  /// Finishes a multi-month write that was interrupted (see [saveMonths]).
  /// Called automatically by [create]. Returns true if something was repaired.
  Future<bool> recoverPendingWrite() async {
    const key = AppConstants.pendingWriteKey;
    if (!_prefs.containsKey(key)) return false;

    Map<String, dynamic>? journal;
    try {
      final decoded = jsonDecode(_prefs.getString(key)!);
      if (decoded is Map<String, dynamic>) journal = decoded;
    } catch (_) {
      // An unreadable journal means step 1 itself never finished, so no month
      // was changed yet. Dropping the journal is safe.
    }

    if (journal != null) {
      for (final entry in journal.entries) {
        final records = entry.value;
        if (AppConstants.expensesKeyPattern.hasMatch(entry.key) &&
            records is List) {
          await _writeMonthJson(entry.key, records);
        }
      }
    }
    await _remove(key);
    return journal != null;
  }

  // ===========================================================================
  // Currency cache (P1 owns storage; P2 calls these methods)
  // ===========================================================================

  /// Every valid cached rate, keyed by currency code.
  /// Unreadable entries are ignored (they are only a cache).
  Map<String, CurrencyRate> readCachedRates() {
    final Object? decoded;
    try {
      final raw = _prefs.getString(AppConstants.currencyCacheKey);
      if (raw == null) return {};
      decoded = jsonDecode(raw);
    } catch (_) {
      return {};
    }
    if (decoded is! Map<String, dynamic>) return {};

    final rates = <String, CurrencyRate>{};
    for (final entry in decoded.entries) {
      try {
        final value = entry.value;
        if (value is! Map<String, dynamic>) continue;
        final rate = CurrencyRate.fromJson(value);
        // The map key and the rate's own code must agree.
        if (rate.currencyCode == entry.key) rates[entry.key] = rate;
      } catch (_) {
        // Skip just this entry.
      }
    }
    return rates;
  }

  /// The cached rate for [currencyCode], or `null` if there is none.
  /// The returned rate always carries its real timestamp, so the UI can show
  /// "rate from 1 Mar 2028, 09:00" when offline.
  CurrencyRate? readCachedRate(String currencyCode) =>
      readCachedRates()[currencyCode.trim().toUpperCase()];

  /// Stores one real quote. See [cacheRates].
  Future<void> cacheRate(CurrencyRate rate) => cacheRates([rate]);

  /// Stores several real quotes in one write.
  ///
  /// A quote only replaces the cached one if its timestamp is NEWER, so an
  /// old response arriving late can never overwrite a fresher rate.
  Future<void> cacheRates(Iterable<CurrencyRate> newRates) async {
    final rates = readCachedRates();
    var changed = false;
    for (final rate in newRates) {
      final existing = rates[rate.currencyCode];
      if (existing == null || rate.timestamp.isAfter(existing.timestamp)) {
        rates[rate.currencyCode] = rate;
        changed = true;
      }
    }
    if (!changed) return;
    await _writeString(
      AppConstants.currencyCacheKey,
      jsonEncode({
        for (final entry in rates.entries) entry.key: entry.value.toJson(),
      }),
    );
  }

  /// Removes all cached rates.
  Future<void> clearCurrencyCache() => _remove(AppConstants.currencyCacheKey);

  // ===========================================================================
  // Private helpers
  // ===========================================================================

  /// Writes one month's JSON list, or removes the key when the list is empty
  /// so empty months don't pile up in storage.
  Future<void> _writeMonthJson(String monthKey, List<dynamic> records) {
    if (records.isEmpty) return _remove(monthKey);
    return _writeString(monthKey, jsonEncode(records));
  }

  /// Rejects keys that aren't `expenses_YYYY_MM`.
  void _checkMonthKey(String monthKey) {
    if (!AppConstants.expensesKeyPattern.hasMatch(monthKey)) {
      throw AppException(
        AppErrorCode.invalidData,
        '"$monthKey" is not a valid month key',
      );
    }
  }

  /// Checks a write before anything is saved, so a bad call changes nothing.
  void _checkBatch(Map<String, List<Expense>> months) {
    final ids = <String>{};
    for (final entry in months.entries) {
      _checkMonthKey(entry.key);
      for (final expense in entry.value) {
        if (expense.monthKey != entry.key) {
          throw AppException(
            AppErrorCode.invalidData,
            'Expense ${expense.id} belongs to ${expense.monthKey}, '
            'not ${entry.key}',
          );
        }
        if (!ids.add(expense.id)) {
          throw AppException(
            AppErrorCode.invalidData,
            'Expense ID ${expense.id} appears more than once',
          );
        }
      }
    }
  }

  /// Copies an unreadable value to `backup_<key>` before it can be
  /// overwritten. Keeps the FIRST backup (the original damaged data).
  /// A failed backup must not stop the app from loading, so errors are
  /// ignored here.
  Future<void> _backup(String key) async {
    final backupKey = '${AppConstants.backupKeyPrefix}$key';
    if (_prefs.containsKey(backupKey)) return;
    try {
      final raw = _prefs.get(key);
      if (raw == null) return;
      await _prefs.setString(backupKey, raw is String ? raw : raw.toString());
    } catch (_) {
      // Ignore: loading continues without a backup.
    }
  }

  /// Writes a string and converts any failure into AppException.
  Future<void> _writeString(String key, String value) async {
    final bool saved;
    try {
      saved = await _prefs.setString(key, value);
    } catch (error, stackTrace) {
      throw AppException(
        AppErrorCode.storageWrite,
        'Could not save "$key"',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    // setString returns false when the platform refused the write.
    if (!saved) {
      throw AppException(AppErrorCode.storageWrite, 'Could not save "$key"');
    }
  }

  /// Removes a key and converts any failure into AppException.
  Future<void> _remove(String key) async {
    final bool removed;
    try {
      removed = await _prefs.remove(key);
    } catch (error, stackTrace) {
      throw AppException(
        AppErrorCode.storageWrite,
        'Could not remove "$key"',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (!removed) {
      throw AppException(AppErrorCode.storageWrite, 'Could not remove "$key"');
    }
  }
}

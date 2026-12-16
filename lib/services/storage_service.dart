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

  /// Problems found while finishing an interrupted write at startup (see
  /// [recoverPendingWrite]). P1-T3's startup state shows them once, like
  /// load warnings. Empty when nothing was wrong.
  List<AppException> get recoveryWarnings => List.unmodifiable(_recovery);
  final List<AppException> _recovery = [];

  /// Serializes every read-modify-write of shared keys (the journal, month
  /// keys during a batch, the rate cache) inside this app instance, so two
  /// overlapping calls cannot interleave their writes. SharedPreferences
  /// has no transactions, so this does NOT protect against a second
  /// isolate or process writing the same keys.
  Future<void> _queue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// AUDIT 6 (R6-1, R6-2): SharedPreferences changes its in-memory copy
  /// BEFORE the platform confirms a write or remove, and does not undo it
  /// when the platform refuses or fails. Every read here (and the journal
  /// check before a save) uses that copy. So after ANY failed write or
  /// remove the copy is re-read from the platform at once ([_resync]):
  /// a rejected expense, setting or rate is never readable, and a journal
  /// the platform kept is seen again and finished before the next save.
  ///
  /// If that re-read fails too, nothing in memory can be trusted: [_unsure]
  /// stays true, and every later read or write re-reads first and fails
  /// (before changing anything) until a re-read works. Cached rates read as
  /// empty meanwhile (they are only a cache).
  bool _unsure = false;

  Future<void> _resync() async {
    try {
      await _prefs.reload();
      _unsure = false;
    } catch (_) {
      _unsure = true;
    }
  }

  /// Throws [AppException] ([code]) if storage cannot be re-read after an
  /// earlier failed write. A no-op in the normal case.
  Future<void> _ensureTrusted(AppErrorCode code) async {
    if (!_unsure) return;
    await _resync();
    if (_unsure) {
      throw AppException(
        code,
        'Storage could not be re-read after a failed write',
      );
    }
  }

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
    // R7-1: getInstance() returns the SAME in-memory copy on a Retry in
    // this process, and an earlier failed start may have left it wrong
    // (e.g. a journal removal the platform refused). Re-read the platform
    // before recovery; if that fails, startup fails (Retry) and nothing
    // is written.
    service._unsure = true;
    try {
      await service.recoverPendingWrite();
    } on AppException catch (error, stackTrace) {
      // One code for "startup could not finish" (reviewer #6), so P1-T3
      // shows its Retry screen for this too. The journal is kept and
      // retried on the next start.
      throw AppException(
        AppErrorCode.storageRead,
        'Could not finish an interrupted save at startup',
        cause: error,
        stackTrace: stackTrace,
      );
    }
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
    await _ensureTrusted(AppErrorCode.storageRead);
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
      final backedUp = await _backup(key);
      return StorageResult(AppSettings.initial(), [
        AppException(
          AppErrorCode.corruptData,
          'Saved settings were unreadable and were reset '
          '(${_backupNote(backedUp)}; ${error.runtimeType})',
          // No cause: a decoder error carries the raw stored text (A4).
          stackTrace: stackTrace,
        ),
      ]);
    }
  }

  /// Saves the settings. Throws [AppException] (storageWrite) on failure.
  /// Queued with the other writes, so it never runs while an earlier
  /// failed write is still being re-read.
  Future<void> saveSettings(AppSettings settings) {
    final encoded = jsonEncode(settings.toJson());
    return _serialized(() async {
      await _ensureTrusted(AppErrorCode.storageWrite);
      await _writeString(AppConstants.settingsKey, encoded);
    });
  }

  // ===========================================================================
  // Expenses
  // ===========================================================================

  /// All month keys that currently hold expenses, oldest first,
  /// e.g. `[expenses_2028_02, expenses_2028_03]`.
  ///
  /// Reads the in-memory copy as it is NOW, with no trust check: after a
  /// failed write it can miss a month the platform still holds (audit 9
  /// R9-1). To load expenses, use [loadExpenseMonths].
  List<String> storedMonthKeys() =>
      _prefs.getKeys().where(AppConstants.expensesKeyPattern.hasMatch).toList()
        ..sort();

  /// Loads one month.
  ///
  /// Each expense is read separately, so one broken record is skipped while
  /// the others in the same month still load. If anything is skipped, the
  /// month's original text is backed up first.
  Future<StorageResult<List<Expense>>> loadMonth(String monthKey) async {
    await _ensureTrusted(AppErrorCode.storageRead);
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
      final backedUp = await _backup(monthKey);
      return StorageResult(<Expense>[], [
        AppException(
          AppErrorCode.corruptData,
          '$monthKey could not be read '
          '(${_backupNote(backedUp)}; ${error.runtimeType})',
          // No cause: a decoder error carries the month's raw JSON, which
          // includes titles and private notes (A4).
          stackTrace: stackTrace,
        ),
      ]);
    }

    // Step 2: turn each record into an Expense, skipping broken ones.
    final expenses = <Expense>[];
    final seenIds = <String>{};
    var skipped = 0;
    String? firstError; // a TYPE or fixed text only, never record content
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
          firstError ??= 'duplicate ID';
        }
      } catch (error) {
        skipped++;
        firstError ??= '${error.runtimeType}';
      }
    }

    if (skipped == 0) return StorageResult(expenses);

    final backedUp = await _backup(monthKey);
    return StorageResult(expenses, [
      AppException(
        AppErrorCode.corruptData,
        '$skipped record(s) in $monthKey were skipped '
        '(${_backupNote(backedUp)}; first problem: $firstError)',
      ),
    ]);
  }

  /// Loads every stored month, newest expense first.
  ///
  /// An ID found in two months (possible only after a crash in very old
  /// data) is kept once and reported as a warning, so "reloading returns
  /// the original expense ID once" always holds.
  ///
  /// LIMITS (audit 10): not queued with writes and does NOT finish a
  /// pending journal, so after a failed rollback it can return half of an
  /// interrupted move. Fine for a read-only view or export; never plan a
  /// change (a saveMonths) from it. The expenses provider uses
  /// [loadExpenseMonths] for that.
  Future<StorageResult<List<Expense>>> loadAllExpenses() async {
    await _ensureTrusted(AppErrorCode.storageRead);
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

  /// Loads every stored month as month key → records, from a state that
  /// is known to match the platform (audit 9 R9-1, R9-2). In the write
  /// queue, before anything is listed:
  ///   1. if an earlier write failed, storage is re-read from the platform;
  ///   2. a journal left by a save whose rollback failed is finished.
  /// Only then are the month keys listed and read, so a month hidden by a
  /// rejected removal, or half of an interrupted move, is never returned
  /// as the truth.
  ///
  /// Throws [AppException] (storageRead) if either step fails; nothing is
  /// returned then, and the caller must not plan changes. Warnings are the
  /// per-month ones of [loadMonth] plus any recovery warning added now.
  /// Months are returned exactly as stored (oldest first); an ID in two
  /// months is the caller's to resolve.
  Future<StorageResult<Map<String, List<Expense>>>> loadExpenseMonths() =>
      _serialized(() async {
        await _ensureTrusted(AppErrorCode.storageRead);
        final recoveryBefore = _recovery.length;
        if (_prefs.containsKey(AppConstants.pendingWriteKey)) {
          try {
            await _recoverPendingWriteNow();
          } on AppException catch (error, stackTrace) {
            throw AppException(
              AppErrorCode.storageRead,
              'Could not finish an interrupted save',
              cause: error,
              stackTrace: stackTrace,
            );
          }
        }
        final months = <String, List<Expense>>{};
        final warnings = <AppException>[..._recovery.skip(recoveryBefore)];
        for (final key in storedMonthKeys()) {
          final month = await loadMonth(key);
          warnings.addAll(month.warnings);
          months[key] = month.value;
        }
        return StorageResult(months, warnings);
      });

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
    // R5-1: copy the map and every list NOW. The queued write runs later;
    // reading the caller's objects then would let a caller that reuses or
    // clears its list change (or empty, i.e. delete) a validated save.
    // The same copy is validated and written. Expense is immutable.
    final snapshot = <String, List<Expense>>{
      for (final entry in months.entries)
        entry.key: List.unmodifiable(entry.value),
    };
    if (snapshot.isEmpty) return;
    _checkBatch(snapshot);
    await _serialized(() => _saveMonthsNow(snapshot));
  }

  Future<void> _saveMonthsNow(Map<String, List<Expense>> months) async {
    // R6-1: the journal check below must see what the PLATFORM holds.
    await _ensureTrusted(AppErrorCode.storageWrite);
    // A journal left by an earlier save that failed and could not be rolled
    // back is finished FIRST, so this save never runs on top of half-written
    // months and a later restart never replays an old journal over newer
    // data (reviewer #1).
    if (_prefs.containsKey(AppConstants.pendingWriteKey)) {
      // AUDIT 9 R9-2 (safety net): the caller planned this save from what
      // it last read. If finishing the journal CHANGED any month, that
      // plan is stale and writing it could overwrite the recovered rows,
      // so the save is refused (nothing of it written); the caller must
      // read again. A journal that matches disk (commit point, R5-2)
      // changes nothing and the save goes on.
      final before = _rawMonths();
      await _recoverPendingWriteNow();
      if (!_sameRaw(before, _rawMonths())) {
        throw const AppException(
          AppErrorCode.storageWrite,
          'An interrupted save was finished first; read the months again '
          'before saving',
        );
      }
    }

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

    // The months as they are now, to roll back a failed write.
    final previous = <String, String?>{
      for (final key in encoded.keys) key: _rawString(key),
    };

    await _writeString(AppConstants.pendingWriteKey, jsonEncode(encoded));
    try {
      for (final entry in encoded.entries) {
        await _writeMonthJson(entry.key, entry.value);
      }
    } on AppException {
      // A failed save must change NOTHING: the provider keeps its old state,
      // so disk must match it. Restore every month, then drop the journal.
      // If the rollback fails too, the journal stays and is finished at the
      // next save or start, so an expense is never in neither month for
      // good.
      var restored = false;
      try {
        for (final entry in previous.entries) {
          final old = entry.value;
          if (old == null) {
            await _remove(entry.key);
          } else {
            await _writeString(entry.key, old);
          }
        }
        restored = true;
        await _remove(AppConstants.pendingWriteKey);
      } on AppException {
        // R5-2: months restored but the journal could not be removed. It
        // must not keep describing the FAILED save (finishing it later
        // would apply a save the caller was told failed), so replace it
        // with the restored state: finishing that changes nothing.
        if (restored) await _rewriteJournalAs(previous);
      }
      rethrow;
    }

    // COMMIT POINT (R5-2): every month is written, so the save succeeded
    // and the caller may apply its new state. Removing the journal is only
    // cleanup. If it fails, the journal describes exactly what is on disk
    // now; the next save finishes it first (no change) and must remove it
    // before writing anything, and a restart replays it with no change.
    // So success here never disagrees with storage.
    try {
      await _remove(AppConstants.pendingWriteKey);
    } on AppException {
      // Left for the next save or start (see above).
    }
  }

  /// Best effort: makes the journal describe [months] as raw stored text
  /// (missing → empty list). If that cannot be written, or a month's text
  /// is not valid JSON (the journal would then fail validation and be
  /// quarantined, touching no month), nothing more can be done here.
  Future<void> _rewriteJournalAs(Map<String, String?> months) async {
    try {
      await _writeString(
        AppConstants.pendingWriteKey,
        jsonEncode({
          for (final entry in months.entries)
            entry.key: entry.value == null
                ? <Object>[]
                : jsonDecode(entry.value!),
        }),
      );
    } catch (_) {
      // Keep whatever journal is there.
    }
  }

  /// Every stored month as its raw text (for [_saveMonthsNow]'s check).
  Map<String, String?> _rawMonths() => {
    for (final key in storedMonthKeys()) key: _rawString(key),
  };

  static bool _sameRaw(Map<String, String?> a, Map<String, String?> b) =>
      a.length == b.length &&
      a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);

  /// The stored text of [key], or `null` if it is missing. A non-string
  /// value (corruption) is kept as its text.
  String? _rawString(String key) {
    final raw = _prefs.get(key);
    return raw == null ? null : (raw is String ? raw : raw.toString());
  }

  /// Finishes a multi-month write that was interrupted (see [saveMonths]).
  /// Called automatically by [create]. Returns true if months were written.
  ///
  /// SAFETY (audit A3): the WHOLE journal is checked before anything is
  /// written. A real journal from [saveMonths] always passes: every key is
  /// a month key, every value a list of valid expenses that belong to that
  /// month, and no ID appears twice. Anything else is corruption, and
  /// replaying "the parts that look fine" could erase a valid month (an
  /// empty list means "delete this month"). So a journal that fails any
  /// check is QUARANTINED: copied to `backup_pending_write`, removed, no
  /// month is touched, and a warning is added to [recoveryWarnings].
  /// Replaying a valid journal twice gives the same result (whole-month
  /// writes).
  Future<bool> recoverPendingWrite() => _serialized(_recoverPendingWriteNow);

  Future<bool> _recoverPendingWriteNow() async {
    const key = AppConstants.pendingWriteKey;
    await _ensureTrusted(AppErrorCode.storageWrite);
    if (!_prefs.containsKey(key)) return false;

    final journal = _validJournal();
    if (journal == null) {
      final backedUp = await _backup(key);
      _recovery.add(
        AppException(
          AppErrorCode.corruptData,
          'An interrupted save could not be finished safely; recovery '
          'changed no month, but months written before the interruption '
          'may be incomplete (${_backupNote(backedUp)})',
        ),
      );
      // Removed only once a copy exists (reviewer #4).
      if (backedUp != null) await _remove(key);
      return false;
    }

    for (final entry in journal.entries) {
      await _writeMonthJson(entry.key, entry.value);
    }
    await _remove(key);
    return true;
  }

  /// The journal as month key → records, or `null` if ANY part of it is
  /// not exactly what [saveMonths] writes.
  Map<String, List<dynamic>>? _validJournal() {
    final Object? decoded;
    try {
      decoded = jsonDecode(_prefs.getString(AppConstants.pendingWriteKey)!);
    } catch (_) {
      return null; // unreadable or not a string
    }
    // saveMonths writes a journal only for 2+ months (one month is a single
    // write). A one-key journal is never real: replaying `{march: []}`
    // would delete March (reviewer #5).
    if (decoded is! Map<String, dynamic> || decoded.length < 2) return null;

    final ids = <String>{};
    final result = <String, List<dynamic>>{};
    for (final entry in decoded.entries) {
      if (!AppConstants.expensesKeyPattern.hasMatch(entry.key)) return null;
      final records = entry.value;
      if (records is! List) return null;
      for (final record in records) {
        if (record is! Map<String, dynamic>) return null;
        final Expense expense;
        try {
          expense = Expense.fromJson(record);
        } catch (_) {
          return null;
        }
        if (expense.monthKey != entry.key) return null;
        if (!ids.add(expense.id)) return null;
      }
      result[entry.key] = records;
    }
    return result;
  }

  // ===========================================================================
  // Currency cache (P1 owns storage; P2 calls these methods)
  // ===========================================================================

  /// Every valid cached rate, keyed by currency code.
  /// Unreadable entries are ignored (they are only a cache).
  /// Returns a new map the caller may change.
  Map<String, CurrencyRate> readCachedRates() => Map.of(_decodedRates());

  /// The last decoded cache, tied to the exact text it came from. Every
  /// read compares the stored text with [_ratesRaw]: unchanged text (the
  /// usual case, and the same String object from SharedPreferences' memory)
  /// skips the JSON decode; any change, from any writer, decodes again. So
  /// this can never return stale rates. Before this, one getRate decoded
  /// the whole cache 2–3 times (reviewer #8).
  String? _ratesRaw;
  Map<String, CurrencyRate> _ratesDecoded = const {};

  Map<String, CurrencyRate> _decodedRates() {
    // R6-2: memory may hold a rate the platform refused; never offer it as
    // an offline fallback. Re-read on the next cache write or load.
    if (_unsure) return const {};
    final String? raw;
    try {
      raw = _prefs.getString(AppConstants.currencyCacheKey);
    } catch (_) {
      return const {}; // a non-string value: unreadable cache
    }
    if (raw == null) return const {};
    if (raw == _ratesRaw) return _ratesDecoded;
    final decoded = _decodeRates(raw);
    _ratesRaw = raw;
    _ratesDecoded = decoded;
    return decoded;
  }

  static Map<String, CurrencyRate> _decodeRates(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return const {};
    }
    if (decoded is! Map<String, dynamic>) return const {};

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
    return Map.unmodifiable(rates);
  }

  /// The CONFIRMED cached rate for [currencyCode], or `null` (R7-2, R7-3).
  /// Use this for every decision (CurrencyService.getRate).
  ///
  /// - Waits behind queued writes, so a rate write still waiting for the
  ///   platform is never returned as stored: it is read only once the
  ///   platform accepted it (or after the re-read that follows a refusal).
  /// - If storage was left "unsure" by a failed write, re-reads it first,
  ///   so a healed store gives its real rates back without another screen
  ///   having to load something. Still unreadable → `null` (never throws:
  ///   the cache is optional).
  Future<CurrencyRate?> loadCachedRate(String currencyCode) =>
      _serialized(() async {
        if (_unsure) await _resync();
        return readCachedRate(currencyCode);
      });

  /// The cached rate for [currencyCode], or `null` if there is none.
  /// Synchronous view of memory, for display only: it can show a write the
  /// platform has not confirmed yet. Decisions use [loadCachedRate].
  /// The returned rate always carries its real timestamp, so the UI can show
  /// "rate from 1 Mar 2028, 09:00" when offline.
  CurrencyRate? readCachedRate(String currencyCode) =>
      _decodedRates()[currencyCode.trim().toUpperCase()];

  /// Stores one real quote. See [cacheRates].
  Future<void> cacheRate(CurrencyRate rate) => cacheRates([rate]);

  /// Stores several real quotes in one write.
  ///
  /// A quote only replaces the cached one if its timestamp is NEWER, so an
  /// old response arriving late can never overwrite a fresher rate.
  ///
  /// [isReplaceable] (S1, audit A6): an existing entry for which it returns
  /// true is replaced even by an older quote, PER CURRENCY (valid cached
  /// currencies are never touched). The currency service passes its own
  /// validity rule, so this generic storage never copies P2's limits.
  /// An equal timestamp with a different quote also replaces, so storage
  /// agrees with what the currency service just returned.
  /// Serialized with other writes in this app instance (not across
  /// isolates).
  Future<void> cacheRates(
    Iterable<CurrencyRate> newRates, {
    bool Function(CurrencyRate existing)? isReplaceable,
  }) {
    // R5-1: materialize the caller's iterable NOW, not when the queue
    // reaches this write.
    final rates = List<CurrencyRate>.unmodifiable(newRates);
    return _serialized(() => _cacheRatesNow(rates, isReplaceable));
  }

  Future<void> _cacheRatesNow(
    List<CurrencyRate> newRates,
    bool Function(CurrencyRate existing)? isReplaceable,
  ) async {
    await _ensureTrusted(AppErrorCode.storageWrite);
    final rates = readCachedRates();
    var changed = false;
    for (final rate in newRates) {
      final existing = rates[rate.currencyCode];
      if (existing == null ||
          rate.timestamp.isAfter(existing.timestamp) ||
          (rate.timestamp.isAtSameMomentAs(existing.timestamp) &&
              rate != existing) ||
          (isReplaceable?.call(existing) ?? false)) {
        rates[rate.currencyCode] = rate;
        changed = true;
      }
    }
    if (!changed) return;
    final encoded = jsonEncode({
      for (final entry in rates.entries) entry.key: entry.value.toJson(),
    });
    // Not remembered here: the next read decodes this text once, so the
    // memo only ever holds what a real decode returned.
    await _writeString(AppConstants.currencyCacheKey, encoded);
  }

  /// Removes all cached rates.
  /// Queued like every other cache write (R5-4), so a write started before
  /// the clear can never bring rates back after it.
  Future<void> clearCurrencyCache() => _serialized(() async {
    await _ensureTrusted(AppErrorCode.storageWrite);
    await _remove(AppConstants.currencyCacheKey);
  });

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
  ///
  /// Returns whether a backup of [key] now exists, so warnings never claim
  /// a backup that failed (audit A4).
  ///
  /// Returns the key that now holds THIS damaged text, or `null` if no copy
  /// could be made, so a warning never names a backup holding something
  /// else (audit A4, reviewer #4). At most two copies per key: the first
  /// damage (`backup_<key>`) and the latest different one
  /// (`backup_<key>_latest`), so backups cannot grow without limit.
  Future<String?> _backup(String key) async {
    final first = '${AppConstants.backupKeyPrefix}$key';
    final latest = '${first}_latest';
    try {
      final raw = _rawString(key);
      if (raw == null) return null;
      for (final existing in [first, latest]) {
        if (_rawString(existing) == raw) return existing;
      }
      final target = _prefs.containsKey(first) ? latest : first;
      if (await _prefs.setString(target, raw)) return target;
      await _resync(); // R6: memory must not claim a backup that failed
      return null;
    } catch (_) {
      await _resync();
      return null; // loading continues without a backup
    }
  }

  /// "backup kept in `backup_…`" or "backup FAILED".
  static String _backupNote(String? backupKey) => backupKey != null
      ? 'backup kept in $backupKey'
      : 'backup FAILED, original not copied';

  /// Removes every `backup_*` copy. Call after the user has seen the
  /// damaged-data notice: backups can hold titles and notes of expenses the
  /// user later deleted (reviewer #4). Throws [AppException] (storageWrite).
  /// Also empties [recoveryWarnings] once every backup is gone: the notice
  /// was seen, so a reload of the startup state does not show it again.
  Future<void> clearBackups() => _serialized(() async {
    await _ensureTrusted(AppErrorCode.storageWrite);
    for (final key in _prefs.getKeys().toList()) {
      if (key.startsWith(AppConstants.backupKeyPrefix)) await _remove(key);
    }
    _recovery.clear();
  });

  /// Writes a string and converts any failure into AppException.
  Future<void> _writeString(String key, String value) async {
    final bool saved;
    try {
      saved = await _prefs.setString(key, value);
    } catch (error, stackTrace) {
      await _resync();
      throw AppException(
        AppErrorCode.storageWrite,
        'Could not save "$key"',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    // setString returns false when the platform refused the write.
    if (!saved) {
      await _resync();
      throw AppException(AppErrorCode.storageWrite, 'Could not save "$key"');
    }
  }

  /// Removes a key and converts any failure into AppException.
  Future<void> _remove(String key) async {
    final bool removed;
    try {
      removed = await _prefs.remove(key);
    } catch (error, stackTrace) {
      await _resync();
      throw AppException(
        AppErrorCode.storageWrite,
        'Could not remove "$key"',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    if (!removed) {
      await _resync();
      throw AppException(AppErrorCode.storageWrite, 'Could not remove "$key"');
    }
  }
}

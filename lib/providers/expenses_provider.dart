// lib/providers/expenses_provider.dart
//
// Owner: P1 — Core and Data (task P1-T4). Built by P2 with P1's approval
// (notes/p2/p1-implementation-map.md v2); P1 reviews before merge.
//
// CONTRACT
//   expensesProvider : AsyncNotifierProvider<ExpensesNotifier, List<Expense>>
//     loading → expenses are being read from storage
//     data    → every stored expense, each ID once (order: month by month as
//               stored; screens sort through P2's providers)
//     error   → AppException; startup shows Retry
//   actions (return a Future, throw AppException, change NOTHING on failure):
//     add(expense)            new ID only (else invalidData)
//     edit(expense)           same ID (else notFound); moving to another
//                             month is ONE saveMonths of both months.
//                             TASKS.md names it `update`, but AsyncNotifier
//                             already has update(); P1 to approve `edit`.
//     delete(id) → Expense    the deleted record, for P5's Undo snackbar
//     undo(deleted) → bool    puts exactly that record back (same ID, same
//                             data); false if its ID is already present
//     load()                  re-read storage
//   P5 owns the 3-second Undo window: it keeps the Expense returned by
//   delete() and passes it to undo(). Two deletes → each undoes its own row.
//
// RULES (map v2, court C1–C5, C9)
// - Disk is the truth: build() and load() read storage month by month,
//   never a startup snapshot.
// - One queue for every read and change; a change starts from what is on
//   disk now ([_months]) and the state is set only after storage succeeded.
// - Every full read uses StorageService.loadExpenseMonths (audit 9): it
//   re-reads the platform if a write failed and finishes a pending journal
//   BEFORE listing months, so a hidden month or half of a move is never
//   taken as the truth.
// - After a failed write EVERYTHING is read again that way, so the state
//   equals disk even if the platform failed after persisting or a rollback
//   failed. If that read fails, the state becomes an error and changes are
//   refused until load() works (no change is planned on a partial
//   picture). Storage also refuses a save whose plan a journal replay made
//   stale.
// - REPAIR ON LOAD: an ID stored in two months, or a record stored under
//   the wrong month key, is fixed with ONE saveMonths (first copy wins, in
//   month order, as loadAllExpenses does) and reported as a warning. From
//   then on every ID is in exactly its own month, so writing a month never
//   drops or resurrects anything. If the repair cannot be written, loading
//   fails (Retry) and disk is unchanged.
// - Only whole affected months are written (TASKS.md: "rewrite only
//   affected month keys"); an emptied month key is removed by storage.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_exception.dart';
import '../models/expense.dart';
import '../services/storage_service.dart';
import 'serial_queue.dart';
import 'storage_provider.dart';

final expensesProvider = AsyncNotifierProvider<ExpensesNotifier, List<Expense>>(
  ExpensesNotifier.new,
  retry: noRetry,
);

class ExpensesNotifier extends AsyncNotifier<List<Expense>> {
  final SerialQueue _queue = SerialQueue();
  StorageService? _storage;

  /// What storage holds now, by month key (no empty months), as last read
  /// or written in the queue. `null` while unknown: changes are refused.
  Map<String, List<Expense>>? _months;

  List<AppException> _warnings = const [];

  /// Problems found when expenses were last loaded (skipped damaged
  /// records, repaired duplicates). Shown once by startup.
  List<AppException> get loadWarnings => _warnings;

  /// Called by startup after the warnings were shown and backups deleted.
  void clearLoadWarnings() => _warnings = const [];

  @override
  Future<List<Expense>> build() async {
    final storage = await ref.watch(storageProvider.future);
    return _queue.run(() => _read(storage));
  }

  Future<List<Expense>> _read(StorageService storage) async {
    _storage = storage;
    _months = null;
    final (months, warnings) = await _loadRepaired(storage);
    _warnings = List.unmodifiable(warnings);
    _months = months;
    return _flatten(months);
  }

  /// Reads every month through [StorageService.loadExpenseMonths] (trusted,
  /// journal finished) and repairs IDs that are duplicated or misfiled.
  /// Throws [AppException] if storage cannot be read or the repair written.
  Future<(Map<String, List<Expense>>, List<AppException>)> _loadRepaired(
    StorageService storage,
  ) async {
    final loaded = await storage.loadExpenseMonths();
    final stored = loaded.value;
    final warnings = <AppException>[...loaded.warnings];

    final months = <String, List<Expense>>{};
    final seen = <String>{};
    var repaired = 0;
    for (final entry in stored.entries) {
      for (final expense in entry.value) {
        if (!seen.add(expense.id)) {
          repaired++; // a later copy of an ID: dropped
          continue;
        }
        if (expense.monthKey != entry.key) repaired++; // moved home
        (months[expense.monthKey] ??= []).add(expense);
      }
    }

    if (repaired > 0) {
      // Every month whose content changes: all stored keys that differ,
      // plus months that receive a misfiled record.
      final changes = <String, List<Expense>>{
        for (final key in {...stored.keys, ...months.keys})
          if (!_sameList(stored[key], months[key])) key: months[key] ?? [],
      };
      await storage.saveMonths(changes);
      warnings.add(
        AppException(
          AppErrorCode.corruptData,
          '$repaired duplicated or misplaced expense record(s) were fixed; '
          'the first copy of each was kept',
        ),
      );
    }
    return (
      {
        for (final entry in months.entries)
          entry.key: List<Expense>.unmodifiable(entry.value),
      },
      warnings,
    );
  }

  /// Reads the expenses from storage again.
  Future<void> load() async {
    ref.invalidateSelf();
    await future;
  }

  /// Adds a new expense. Throws invalidData if its ID is already stored.
  Future<void> add(Expense expense) => _change((months) {
    if (_find(months, expense.id) != null) {
      throw AppException(
        AppErrorCode.invalidData,
        'Expense ID ${expense.id} already exists',
      );
    }
    final key = expense.monthKey;
    return {
      key: [...?months[key], expense],
    };
  });

  /// Replaces the stored expense with the same ID. A new purchase date in
  /// another month moves it: ONE write of both months.
  Future<void> edit(Expense expense) => _change((months) {
    final oldKey = _requireMonthOf(months, expense.id);
    final newKey = expense.monthKey;
    final without = [
      for (final e in months[oldKey]!)
        if (e.id != expense.id) e,
    ];
    if (oldKey == newKey) {
      return {
        oldKey: [
          for (final e in months[oldKey]!) e.id == expense.id ? expense : e,
        ],
      };
    }
    return {
      oldKey: without,
      newKey: [...?months[newKey], expense],
    };
  });

  /// Deletes the expense with [id] and returns it (for Undo).
  Future<Expense> delete(String id) async {
    late Expense deleted;
    await _change((months) {
      final key = _requireMonthOf(months, id);
      deleted = months[key]!.firstWhere((e) => e.id == id);
      return {
        key: [
          for (final e in months[key]!)
            if (e.id != id) e,
        ],
      };
    });
    return deleted;
  }

  /// Puts [deleted] (as returned by [delete]) back, same ID and data.
  /// Returns false, changing nothing, if its ID is stored again already.
  Future<bool> undo(Expense deleted) async {
    var restored = false;
    await _change((months) {
      if (_find(months, deleted.id) != null) return const {};
      restored = true;
      final key = deleted.monthKey;
      return {
        key: [...?months[key], deleted],
      };
    });
    return restored;
  }

  /// Runs one change in the queue: [plan] gets what is on disk and returns
  /// the new full lists of the months to write (empty map = nothing to do).
  Future<void> _change(
    Map<String, List<Expense>> Function(Map<String, List<Expense>> months) plan,
  ) => _queue.run(() async {
    final storage = _storage;
    final months = _months;
    if (storage == null || months == null) {
      throw const AppException(
        AppErrorCode.storageRead,
        'Expenses are not loaded',
      );
    }
    final changes = plan(months);
    if (changes.isEmpty) return;
    try {
      await storage.saveMonths(changes);
    } on AppException {
      await _rereadAfterFailure(storage);
      rethrow;
    }
    final next = {...months};
    for (final entry in changes.entries) {
      if (entry.value.isEmpty) {
        next.remove(entry.key);
      } else {
        next[entry.key] = List.unmodifiable(entry.value);
      }
    }
    _months = next;
    if (ref.mounted) state = AsyncData(_flatten(next));
  });

  /// After a failed write: what does storage hold now? Usually the old
  /// lists; if the platform failed AFTER persisting, the new ones; if a
  /// rollback failed, whatever finishing its journal gives (audit 9 R9-2).
  /// Read in full and trusted, never just the affected months. If that
  /// fails, nothing is known: changes are refused until load() works.
  Future<void> _rereadAfterFailure(StorageService storage) async {
    _months = null;
    try {
      final (months, _) = await _loadRepaired(storage);
      _months = months;
      if (ref.mounted) state = AsyncData(_flatten(months));
    } on AppException catch (error, stackTrace) {
      if (ref.mounted) state = AsyncError(error, stackTrace);
    }
  }

  String _requireMonthOf(Map<String, List<Expense>> months, String id) {
    final key = _find(months, id);
    if (key == null) {
      throw AppException(AppErrorCode.notFound, 'No expense with ID $id');
    }
    return key;
  }

  static String? _find(Map<String, List<Expense>> months, String id) {
    for (final entry in months.entries) {
      if (entry.value.any((e) => e.id == id)) return entry.key;
    }
    return null;
  }

  static List<Expense> _flatten(Map<String, List<Expense>> months) =>
      List.unmodifiable([
        for (final key in months.keys.toList()..sort()) ...months[key]!,
      ]);

  static bool _sameList(List<Expense>? a, List<Expense>? b) {
    if ((a ?? const []).length != (b ?? const []).length) return false;
    for (var i = 0; i < (a?.length ?? 0); i++) {
      if (a![i] != b![i]) return false;
    }
    return true;
  }
}

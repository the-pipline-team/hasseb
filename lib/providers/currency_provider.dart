// lib/providers/currency_provider.dart
//
// Owner: P2 — Logic and Networking (task P2-T4)
// Used by: P5 Add/Edit (conversion preview, save snapshot), P6 Settings
// (currency status).
//
// PROPOSED CONTRACT (TASKS.md Day 1 lock: needs team approval):
//   currencyServiceProvider : Provider<CurrencyService>
//   currencyProvider(code)  : AsyncNotifierProvider.family<..., RateQuote, String>
//     loading → AsyncLoading
//     data    → RateQuote: rate (EGP per unit), rate.timestamp (real API or
//               cache time, never invented), isCached (live vs cached)
//     error   → AsyncError with an AppException: unsupportedCurrency or
//               rateUnavailable (offline and no valid cached rate)
//     retry() → asks again (cache-first: a valid quote under 24 h old is
//               used with no request, else live, else the newest valid
//               cached quote); no automatic retries (the user taps Retry)
//     quoteForSave() → a FRESH decision for freezing a rate into an expense
//
// LIFECYCLE (review round 2): the family is autoDispose, so a closed form
// drops its quote and a reopened form asks again. An open form re-asks
// [currencyPreviewMaxAgeProvider] (15 min) after each SUCCESSFUL lookup,
// so a preview never stays "live" for hours; a failure is never retried in
// the background (the user taps Retry). P5 must still call quoteForSave() on SAVE and when the
// amount or currency changes (never reuse the preview value), and keep the
// original snapshot on a title-only edit. P3: invalidate currencyProvider
// on app resume.
//
// RULES
// - Only foreign codes in CurrencyService.supportedCodes. EGP never comes
//   here: P5 saves EGP with Expense.egp (rate 1), so EGP and startup never
//   wait for the network.
// - The UI shows rate.timestamp and CurrencyService.attributionText (link
//   to attributionUrl) wherever a rate is shown (API terms).
// - Show a message chosen from AppException.code; never show `cause` or
//   toString() (they can carry network details).
//
// WIRING: CurrencyService needs P1's StorageService. P1's storageProvider is
// not implemented yet, so currencyServiceProvider must be OVERRIDDEN at the
// app root (P3's ProviderScope) with the opened StorageService:
//   ProviderScope(overrides: [
//     currencyServiceProvider.overrideWithValue(CurrencyService(storage)),
//   ], ...)
// When P1-T3 lands, the body becomes
//   (ref) => CurrencyService(ref.watch(storageProvider))
// and the override is no longer needed.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_exception.dart';
import '../services/currency_service.dart';
import 'storage_provider.dart';

/// The app's one CurrencyService, on the app's one StorageService. Built
/// only from storage that is OPEN (AsyncData, not loading or failed), so it
/// never holds an instance that is being replaced. Before that it throws
/// AppException(storageRead): currencyProvider shows an error, EGP entry
/// is unaffected. Rebuilt (fresh session memory) if storage is re-created.
final currencyServiceProvider = Provider<CurrencyService>((ref) {
  final storage = ref.watch(storageProvider);
  if (storage.isLoading || storage.hasError || !storage.hasValue) {
    throw const AppException(
      AppErrorCode.storageRead,
      'Storage is not open yet',
    );
  }
  return CurrencyService(storage.requireValue);
}, retry: noRetry);

/// How long an open form may show a preview before it is asked again.
/// Overridable in tests.
final currencyPreviewMaxAgeProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 15),
);

final currencyProvider = AsyncNotifierProvider.autoDispose
    .family<CurrencyNotifier, RateQuote, String>(
      CurrencyNotifier.new,
      // The user decides when to try again (Retry button); a failing rate
      // request is not repeated in the background.
      retry: (retryCount, error) => null,
    );

class CurrencyNotifier extends AsyncNotifier<RateQuote> {
  CurrencyNotifier(this.currencyCode);

  /// The foreign currency, for example `USD`.
  final String currencyCode;

  /// Re-asks after the preview's max age. Armed only after a SUCCESSFUL
  /// lookup (audit R3-3): a failure waits for the user's Retry.
  Timer? _expiry;

  /// Bumped by every lookup; a lookup publishes only if it is still the
  /// newest, so a slow older one never replaces newer state (audit R4-2).
  int _generation = 0;

  /// The newest lookup (of generation [_generation]), so an older [build]
  /// can hand over to it.
  Future<RateQuote>? _newest;

  @override
  Future<RateQuote> build() async {
    ref.onDispose(_cancelExpiry); // registered before any await
    final generation = ++_generation;
    final lookup = ref.watch(currencyServiceProvider).getRate(currencyCode);
    _newest = lookup;
    try {
      final quote = await lookup;
      if (generation == _generation) {
        _armExpiry();
        return quote;
      }
    } catch (_) {
      // Still the newest: this failure is the state (original stack kept).
      if (generation == _generation) rethrow;
      // AUDIT 10 R10-1: superseded. An older lookup's ERROR must not
      // replace a newer decision either; fall through to the newest.
    }
    // AUDIT 8/9 R8-1: a newer lookup (quoteForSave) started while this one
    // was open. Riverpod publishes whatever build() returns or throws, so
    // this older outcome would replace the save decision on screen. Return
    // the newest lookup's outcome instead (its quote, or its error).
    return _newestOutcome();
  }

  /// Waits for the newest lookup and returns its quote or rethrows its
  /// error (original stack trace). If it is itself superseded while
  /// waiting, success OR failure, follows the newer one, until the lookup
  /// that is still the newest when it finishes.
  Future<RateQuote> _newestOutcome() async {
    while (true) {
      final generation = _generation;
      final lookup = _newest!;
      try {
        final quote = await lookup;
        if (generation == _generation) return quote;
      } catch (_) {
        if (generation == _generation) rethrow;
      }
    }
  }

  /// A fresh service decision for the moment a rate is frozen into an
  /// expense (save, amount or currency change). Never reuses the preview.
  /// Prefers a valid cached quote over a live one dated ahead of the phone
  /// clock; if only such a live quote exists it comes back with
  /// `isAheadOfClock` and the form must ask the user to confirm.
  ///
  /// Throws [AppException] like [CurrencyService.getRate], nothing else.
  ///
  /// If the form closed (this provider was disposed) while the request was
  /// open, the result is still RETURNED to the caller but not published as
  /// preview state (audit R3-2). P5 must check that the form is still open
  /// and that the selected currency and draft still match before saving.
  ///
  /// On failure (audit R4-2) the preview timer is already cancelled, the
  /// error is published as state (the old live preview is no longer shown),
  /// the original exception is rethrown to the caller, and nothing is asked
  /// again until the user taps Retry.
  Future<RateQuote> quoteForSave() async {
    final service = ref.read(currencyServiceProvider); // read before await
    _cancelExpiry();
    final generation = ++_generation;
    final lookup = service.getRate(currencyCode, forSave: true);
    _newest = lookup;
    try {
      final quote = await lookup;
      if (ref.mounted && generation == _generation) {
        state = AsyncData(quote);
        _armExpiry();
      }
      return quote;
    } catch (error, stackTrace) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError<RateQuote>(error, stackTrace);
      }
      rethrow;
    }
  }

  /// Performs an explicit live refresh (bypassing a fresh cache) while
  /// preserving the existing cache as an offline fallback.
  ///
  /// Online → fetches live via Dio, updates the cache, and publishes a live
  /// [RateQuote] (`isCached: false`). Offline → falls back to the existing
  /// valid cached quote (`isCached: true`), or publishes [AsyncError] if no
  /// cached quote is available. Keeps showing the previous quote while loading.
  Future<void> refresh() async {
    if (!ref.mounted) return;
    _cancelExpiry();
    final generation = ++_generation;
    // Riverpod 3's AsyncNotifier.state setter runs asyncTransition() with
    // copyWithPrevious(previous), preserving an existing RateQuote while
    // loading so the UI keeps displaying the previous rate with an inline
    // spinner instead of blanking out.
    state = const AsyncLoading<RateQuote>();
    final CurrencyService service;
    try {
      service = ref.read(currencyServiceProvider);
    } catch (error, stackTrace) {
      _newest = Future<RateQuote>.error(error, stackTrace)..ignore();
      if (ref.mounted && generation == _generation) {
        state = AsyncError<RateQuote>(error, stackTrace);
      }
      return;
    }
    final lookup = service.getRate(currencyCode, forceRefresh: true);
    _newest = lookup;
    try {
      final quote = await lookup;
      if (ref.mounted && generation == _generation) {
        state = AsyncData<RateQuote>(quote);
        _armExpiry();
      }
    } catch (error, stackTrace) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError<RateQuote>(error, stackTrace);
      }
    }
  }

  /// Retries or refreshes the rate. By default (`forceRefresh: true`), asks
  /// the API live (preserving cached quotes as an offline fallback) so an
  /// explicit user tap on Refresh / Retry never turns a live quote into a
  /// cached one. Pass `forceRefresh: false` to use the cache-first reload.
  Future<void> retry({bool forceRefresh = true}) async {
    if (!ref.mounted) return;
    if (forceRefresh) {
      await refresh();
      return;
    }
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // The failure is shown through `state` (AsyncError); nothing to throw.
    }
  }

  void _armExpiry() {
    if (!ref.mounted) return;
    _cancelExpiry();
    _expiry = Timer(ref.read(currencyPreviewMaxAgeProvider), () {
      if (ref.mounted) ref.invalidateSelf();
    });
  }

  void _cancelExpiry() {
    _expiry?.cancel();
    _expiry = null;
  }
}

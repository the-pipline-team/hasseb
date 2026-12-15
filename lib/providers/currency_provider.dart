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
// every [currencyPreviewMaxAgeProvider] (15 min) so a preview never stays
// "live" for hours. P5 must still call quoteForSave() on SAVE and when the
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

import '../services/currency_service.dart';

final currencyServiceProvider = Provider<CurrencyService>(
  (ref) => throw UnimplementedError(
    'currencyServiceProvider must be overridden with a CurrencyService '
    'until P1 storageProvider exists (see currency_provider.dart)',
  ),
);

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

  @override
  Future<RateQuote> build() {
    // Re-ask after the preview's max age while the form stays open.
    final timer = Timer(
      ref.watch(currencyPreviewMaxAgeProvider),
      ref.invalidateSelf,
    );
    ref.onDispose(timer.cancel);
    return ref.watch(currencyServiceProvider).getRate(currencyCode);
  }

  /// A fresh service decision for the moment a rate is frozen into an
  /// expense (save, amount or currency change). Never reuses the preview.
  /// Prefers a valid cached quote over a live one dated ahead of the phone
  /// clock; if only such a live quote exists it comes back with
  /// `isAheadOfClock` and the form must ask the user to confirm.
  /// Throws [AppException] like [CurrencyService.getRate]. Also updates the
  /// preview.
  Future<RateQuote> quoteForSave() async {
    final quote = await ref
        .read(currencyServiceProvider)
        .getRate(currencyCode, forSave: true);
    state = AsyncData(quote);
    return quote;
  }

  /// Asks again (live first, cached fallback). Keeps showing the previous
  /// quote while loading, if there was one.
  Future<void> retry() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // The failure is shown through `state` (AsyncError); nothing to throw.
    }
  }
}

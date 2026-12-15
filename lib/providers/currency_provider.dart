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
//     retry() → asks again; no automatic retries (the user taps Retry)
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

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/currency_service.dart';

final currencyServiceProvider = Provider<CurrencyService>(
  (ref) => throw UnimplementedError(
    'currencyServiceProvider must be overridden with a CurrencyService '
    'until P1 storageProvider exists (see currency_provider.dart)',
  ),
);

final currencyProvider =
    AsyncNotifierProvider.family<CurrencyNotifier, RateQuote, String>(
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
  Future<RateQuote> build() =>
      ref.watch(currencyServiceProvider).getRate(currencyCode);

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

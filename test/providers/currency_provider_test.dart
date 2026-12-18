// test/providers/currency_provider_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T4 / P2-T5)
// currencyProvider: loading → data / error, retry, offline fallback.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/enums/category.dart';
import 'package:hasseb/enums/wallet.dart';
import 'package:hasseb/models/expense.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/providers/currency_provider.dart';
import 'package:hasseb/services/currency_service.dart';
import 'package:hasseb/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/failing_store.dart';

/// The recorded 15 Dec 2026 response (see currency_service_test.dart).
Map<String, dynamic> realResponse() => {
  'result': 'success',
  'time_last_update_unix': 1797292951,
  'base_code': 'EGP',
  'rates': <String, dynamic>{
    'USD': 0.018431,
    'EUR': 0.017147,
    'SAR': 0.069119,
    'AED': 0.067691,
    'GBP': 0.014336,
  },
};

/// Fails while [offline] is true, otherwise answers the recorded response.
class SwitchableAdapter implements HttpClientAdapter {
  bool offline = false;
  int calls = 0;

  /// When set, the next answers wait until it completes.
  Completer<void>? gate;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (gate != null) await gate!.future;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode(realResponse()),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

final testNow = DateTime.utc(2026, 12, 15, 12);

late StorageService store;

Future<(ProviderContainer, SwitchableAdapter)> setUpContainer({
  bool offline = false,
  List<CurrencyRate> cached = const [],
  DateTime Function()? clock,
  Duration previewMaxAge = const Duration(minutes: 15),
}) async {
  SharedPreferences.setMockInitialValues({});
  store = await StorageService.create();
  await store.cacheRates(cached);
  final server = SwitchableAdapter()..offline = offline;
  final container = ProviderContainer.test(
    overrides: [
      currencyServiceProvider.overrideWithValue(
        CurrencyService(store, adapter: server, clock: clock ?? () => testNow),
      ),
      currencyPreviewMaxAgeProvider.overrideWithValue(previewMaxAge),
    ],
  );
  return (container, server);
}

CurrencyRate usd(double rate, DateTime time) =>
    CurrencyRate(currencyCode: 'USD', rate: rate, timestamp: time);

/// Every getRate call waits on its own completer, in call order, so a
/// test decides exactly when each lookup succeeds or fails.
class ScriptedService implements CurrencyService {
  final List<Completer<RateQuote>> calls = [];

  @override
  Future<RateQuote> getRate(
    String currencyCode, {
    bool forSave = false,
    bool forceRefresh = false,
  }) {
    final call = Completer<RateQuote>();
    calls.add(call);
    return call.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('online → loading, then a live USD quote with its API time', () async {
    final (container, _) = await setUpContainer();
    expect(container.read(currencyProvider('USD')), isA<AsyncLoading>());
    final quote = await container.read(currencyProvider('USD').future);
    expect(quote.isCached, isFalse);
    expect(quote.rate.rate, closeTo(54.2564, 0.0001));
    expect(
      quote.rate.timestamp,
      DateTime.fromMillisecondsSinceEpoch(1797292951 * 1000, isUtc: true),
    );
  });

  test(
    'offline with a cached rate → the cached quote with its real time',
    () async {
      final saved = CurrencyRate(
        currencyCode: 'USD',
        rate: 50,
        timestamp: DateTime.utc(2026, 12, 1),
      );
      final (container, _) = await setUpContainer(
        offline: true,
        cached: [saved],
      );
      final quote = await container.read(currencyProvider('USD').future);
      expect(quote.isCached, isTrue);
      expect(quote.rate, saved);
    },
  );

  test(
    'offline, empty cache → AsyncError(rateUnavailable), no auto retry',
    () async {
      final (container, server) = await setUpContainer(offline: true);
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      await expectLater(
        container.read(currencyProvider('USD').future),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.rateUnavailable,
          ),
        ),
      );
      final state = sub.read();
      expect(state.hasError, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(server.calls, 1, reason: 'no background retries');
    },
  );

  test('retry after coming back online → live quote', () async {
    final (container, server) = await setUpContainer(offline: true);
    final sub = container.listen(currencyProvider('EUR'), (_, _) {});
    await expectLater(
      container.read(currencyProvider('EUR').future),
      throwsA(isA<AppException>()),
    );
    server.offline = false;
    await container.read(currencyProvider('EUR').notifier).retry();
    final state = sub.read();
    expect(state.hasValue, isTrue);
    expect(state.value!.isCached, isFalse);
    expect(server.calls, 2);
  });

  test('EGP or an unknown code → unsupportedCurrency, no request', () async {
    final (container, server) = await setUpContainer();
    for (final code in ['EGP', 'XYZ']) {
      await expectLater(
        container.read(currencyProvider(code).future),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.unsupportedCurrency,
          ),
        ),
      );
    }
    expect(server.calls, 0);
  });

  test(
    'USD and EUR read together → one request (N2 through providers)',
    () async {
      final (container, server) = await setUpContainer();
      await Future.wait([
        container.read(currencyProvider('USD').future),
        container.read(currencyProvider('EUR').future),
      ]);
      expect(server.calls, 1);
    },
  );

  test('without an override → a clear error, not a silent fake', () {
    final container = ProviderContainer.test();
    expect(() => container.read(currencyServiceProvider), throwsA(anything));
  });

  group('Review round 2: quote lifecycle', () {
    test('open form: after its max age the preview asks again and shows the '
        'newer stored rate', () async {
      var now = testNow;
      final (container, _) = await setUpContainer(
        clock: () => now,
        previewMaxAge: const Duration(milliseconds: 50),
      );
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      expect(
        (await container.read(currencyProvider('USD').future)).rate.rate,
        closeTo(54.2564, 0.0001),
      );
      // 48 h later another screen stored a newer USD quote of 51.
      now = testNow.add(const Duration(hours: 48));
      await store.cacheRates([usd(51, now.subtract(const Duration(hours: 1)))]);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final quote = await container.read(currencyProvider('USD').future);
      expect(quote.rate.rate, 51);
      expect(quote.isCached, isTrue);
      expect(sub.read().value!.rate.rate, 51);
    });

    test('reopened form (no listener in between) → asks again', () async {
      var now = testNow;
      final (container, _) = await setUpContainer(clock: () => now);
      final first = container.listen(currencyProvider('USD'), (_, _) {});
      await container.read(currencyProvider('USD').future);
      first.close(); // form closed → autoDispose
      await Future<void>.delayed(Duration.zero);
      now = testNow.add(const Duration(hours: 48));
      await store.cacheRates([usd(51, now.subtract(const Duration(hours: 1)))]);
      final again = await container.read(currencyProvider('USD').future);
      expect(again.rate.rate, 51);
    });

    test(
      'quoteForSave: a fresh decision even while the preview is stale',
      () async {
        var now = testNow;
        final (container, _) = await setUpContainer(clock: () => now);
        final sub = container.listen(currencyProvider('USD'), (_, _) {});
        await container.read(currencyProvider('USD').future);
        now = testNow.add(const Duration(hours: 48));
        await store.cacheRates([
          usd(51, now.subtract(const Duration(hours: 1))),
        ]);
        // The preview still holds the old value (max age 15 min not reached)…
        expect(sub.read().value!.rate.rate, closeTo(54.2564, 0.0001));
        // …but saving asks the service again.
        final forSave = await container
            .read(currencyProvider('USD').notifier)
            .quoteForSave();
        expect(forSave.rate.rate, 51);
        expect(sub.read().value!.rate.rate, 51, reason: 'preview updated');
      },
    );

    test(
      'offline after expiry: quoteForSave falls back to the valid cache',
      () async {
        var now = testNow;
        final (container, server) = await setUpContainer(clock: () => now);
        final sub = container.listen(currencyProvider('USD'), (_, _) {});
        await container.read(currencyProvider('USD').future); // live, stored
        now = testNow.add(const Duration(hours: 30)); // older than 24 h
        server.offline = true;
        final forSave = await container
            .read(currencyProvider('USD').notifier)
            .quoteForSave();
        expect(forSave.isCached, isTrue);
        expect(forSave.rate.rate, closeTo(54.2564, 0.0001));
        expect(sub.read().hasValue, isTrue);
      },
    );
  });

  group('Review round 3', () {
    test('R3-2: form closed during quoteForSave → result returned, no '
        'UnmountedRefException', () async {
      final (container, server) = await setUpContainer();
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      await container.read(currencyProvider('USD').future);
      final notifier = container.read(currencyProvider('USD').notifier);
      // The stored quote is fresh, so make the save decision need the
      // network: clear the cache first.
      await store.clearCurrencyCache();
      server.gate = Completer<void>();
      final saving = notifier.quoteForSave();
      sub.close(); // the form closes while the request is open
      await Future<void>.delayed(Duration.zero);
      server.gate!.complete();
      final quote = await saving;
      expect(quote.rate.rate, closeTo(54.2564, 0.0001));
    });

    test(
      'R3-2: delayed FAILURE after closing → AppException, nothing else',
      () async {
        final (container, server) = await setUpContainer();
        final sub = container.listen(currencyProvider('USD'), (_, _) {});
        await container.read(currencyProvider('USD').future);
        final notifier = container.read(currencyProvider('USD').notifier);
        await store.clearCurrencyCache();
        server
          ..gate = Completer<void>()
          ..offline = true;
        final saving = notifier.quoteForSave();
        sub.close();
        await Future<void>.delayed(Duration.zero);
        server.gate!.complete();
        await expectLater(saving, throwsA(isA<AppException>()));
      },
    );

    test('R3-2: a newly opened form after the close works normally', () async {
      final (container, server) = await setUpContainer();
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      await container.read(currencyProvider('USD').future);
      final notifier = container.read(currencyProvider('USD').notifier);
      await store.clearCurrencyCache();
      server.gate = Completer<void>();
      final saving = notifier.quoteForSave();
      sub.close();
      await Future<void>.delayed(Duration.zero);
      server.gate!.complete();
      await saving;
      server.gate = null;
      final again = container.listen(currencyProvider('EUR'), (_, _) {});
      final eur = await container.read(currencyProvider('EUR').future);
      expect(eur.rate.currencyCode, 'EUR');
      again.close();
    });

    test(
      'R3-3: offline failure is NOT re-asked by the timer; Retry is',
      () async {
        final (container, server) = await setUpContainer(
          offline: true,
          previewMaxAge: const Duration(milliseconds: 50),
        );
        final sub = container.listen(currencyProvider('USD'), (_, _) {});
        await expectLater(
          container.read(currencyProvider('USD').future),
          throwsA(isA<AppException>()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
        expect(server.calls, 1, reason: '5 expiry intervals, still 1 request');
        await container.read(currencyProvider('USD').notifier).retry();
        expect(server.calls, 2, reason: 'one explicit retry = one request');
        expect(sub.read().hasError, isTrue);
      },
    );

    test('R3-3: after success the timer refreshes (cache-first, no extra '
        'request while the stored quote is fresh)', () async {
      final (container, server) = await setUpContainer(
        previewMaxAge: const Duration(milliseconds: 50),
      );
      var builds = 0;
      final sub = container.listen(currencyProvider('USD'), (_, next) {
        if (next.hasValue && !next.isLoading) builds++;
      });
      await container.read(currencyProvider('USD').future);
      await Future<void>.delayed(const Duration(milliseconds: 180));
      expect(builds, greaterThanOrEqualTo(2), reason: 'refreshed');
      expect(server.calls, 1, reason: 'refreshes used the fresh cache');
      sub.close();
    });
  });

  test('Review round 4: success → failed save → no background request until '
      'Retry', () async {
    final (container, server) = await setUpContainer(
      previewMaxAge: const Duration(milliseconds: 150),
    );
    final sub = container.listen(currencyProvider('USD'), (_, _) {});
    await container.read(currencyProvider('USD').future); // call 1
    await store.clearCurrencyCache();
    server.offline = true;
    await expectLater(
      container.read(currencyProvider('USD').notifier).quoteForSave(),
      throwsA(isA<AppException>()), // call 2, original exception kept
    );
    expect(sub.read().hasError, isTrue, reason: 'old live preview gone');
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(server.calls, 2, reason: 'no unsolicited request');
    server.offline = false;
    await container.read(currencyProvider('USD').notifier).retry();
    expect(server.calls, 3);
    expect(sub.read().hasValue, isTrue);
    expect(sub.read().hasError, isFalse);
  });

  group('audit 8/9 R8-1: an earlier preview never replaces a newer quote', () {
    // API time of the recorded response: 2026-12-15 00:02:31 UTC.
    final olderThanLive = DateTime.utc(2026, 12, 15);

    Future<
      (
        ProviderContainer,
        SwitchableAdapter,
        ProviderSubscription<AsyncValue<RateQuote>>,
      )
    >
    pausedPreview() async {
      final (container, server) = await setUpContainer();
      server.gate = Completer<void>();
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      for (var i = 0; i < 100 && server.calls == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(server.calls, 1, reason: 'preview request is open');
      return (container, server, sub);
    }

    test('delayed success: state keeps the save quote', () async {
      final (container, server, sub) = await pausedPreview();
      await store.cacheRates([usd(50, olderThanLive)]);
      final saved = await container
          .read(currencyProvider('USD').notifier)
          .quoteForSave();
      expect(saved.rate.rate, 50);
      server.gate!.complete();
      final shown = await container.read(currencyProvider('USD').future);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(shown.rate.rate, 50);
      expect(sub.read().requireValue.rate.rate, 50);
      sub.close();
    });

    test('delayed failure: state keeps the save quote', () async {
      final (container, server, sub) = await pausedPreview();
      server.offline = true;
      await store.cacheRates([usd(50, olderThanLive)]);
      final saved = await container
          .read(currencyProvider('USD').notifier)
          .quoteForSave();
      server.gate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(sub.read().hasError, isFalse);
      expect(sub.read().requireValue, same(saved));
      sub.close();
    });

    test(
      'save quote fails while the preview is open: the error stays',
      () async {
        final (container, server, sub) = await pausedPreview();
        server.offline = true;
        final notifier = container.read(currencyProvider('USD').notifier);
        final failed = expectLater(
          notifier.quoteForSave(),
          throwsA(isA<AppException>()),
        );
        await Future<void>.delayed(Duration.zero);
        server.gate!.complete();
        await failed;
        final callsAtFailure = server.calls;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(sub.read().hasError, isTrue);
        expect(
          server.calls,
          callsAtFailure,
          reason: 'no request after the failure',
        );
        sub.close();
      },
    );

    test('form closed while both are open: save quote returned, nothing '
        'published, no error', () async {
      final (container, server, sub) = await pausedPreview();
      await store.cacheRates([usd(50, olderThanLive)]);
      final pending = container
          .read(currencyProvider('USD').notifier)
          .quoteForSave();
      sub.close();
      await Future<void>.delayed(Duration.zero);
      server.gate!.complete();
      expect((await pending).rate.rate, 50);
    });

    Future<void> releaseOffline(SwitchableAdapter server) async {
      server.offline = true;
      server.gate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    test('R10-1: preview later FAILS (cache cleared meanwhile) → the save '
        'quote stays, no error', () async {
      final (container, server, sub) = await pausedPreview();
      await store.cacheRates([usd(50, olderThanLive)]);
      final saved = await container
          .read(currencyProvider('USD').notifier)
          .quoteForSave();
      expect(sub.read().requireValue, same(saved));
      await store.clearCurrencyCache();
      await releaseOffline(server);
      expect(sub.read().hasError, isFalse);
      expect(sub.read().requireValue, same(saved));
      sub.close();
    });

    test(
      'R10-1: preview later FAILS because storage became unreadable '
      '(refused expense write + failed re-read) → the save quote stays',
      () async {
        final disk = FailingStore();
        useStore(disk);
        final storage = await StorageService.create();
        final server = SwitchableAdapter()..gate = Completer<void>();
        final container = ProviderContainer.test(
          overrides: [
            currencyServiceProvider.overrideWithValue(
              CurrencyService(storage, adapter: server, clock: () => testNow),
            ),
          ],
        );
        final sub = container.listen(currencyProvider('USD'), (_, _) {});
        for (var i = 0; i < 100 && server.calls == 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        await storage.cacheRates([usd(50, olderThanLive)]);
        final saved = await container
            .read(currencyProvider('USD').notifier)
            .quoteForSave();
        expect(saved.rate.rate, 50);

        disk.refuseSet.add('expenses_2026_12');
        disk.failReads = true;
        await expectLater(
          storage.saveMonth('expenses_2026_12', [
            Expense.egp(
              id: 'x',
              title: 'Tea',
              amount: 5,
              category: ExpenseCategory.food,
              wallet: Wallet.cash,
              date: DateTime(2026, 12, 15, 9),
              savedAt: DateTime(2026, 12, 15, 9),
            ),
          ]),
          throwsA(isA<AppException>()),
        );
        await releaseOffline(server);
        expect(sub.read().hasError, isFalse);
        expect(sub.read().requireValue, same(saved));
        sub.close();
      },
    );

    test('R10-1: several overlapping save quotes → the newest one is shown, '
        'even when older lookups fail; a real latest failure stays '
        'visible with its code', () async {
      final (container, server, sub) = await pausedPreview();
      final notifier = container.read(currencyProvider('USD').notifier);
      await store.cacheRates([usd(50, olderThanLive)]);
      final first = await notifier.quoteForSave();
      await store.cacheRates([usd(55, olderThanLive)]);
      final second = await notifier.quoteForSave();
      expect((first.rate.rate, second.rate.rate), (50, 55));
      await store.clearCurrencyCache();
      await releaseOffline(server);
      expect(sub.read().requireValue, same(second));

      server.gate = null;
      await expectLater(
        notifier.quoteForSave(),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.rateUnavailable,
          ),
        ),
      );
      expect(
        sub.read().error,
        isA<AppException>().having(
          (e) => e.code,
          'code',
          AppErrorCode.rateUnavailable,
        ),
      );
      sub.close();
    });

    for (final aFails in [true, false]) {
      test('R10-1: the lookup build() hands over to is superseded and then '
          '${aFails ? 'FAILS' : 'SUCCEEDS'} → build follows the newer one '
          '(scripted timing)', () async {
        final service = ScriptedService();
        final container = ProviderContainer.test(
          overrides: [currencyServiceProvider.overrideWithValue(service)],
        );
        final sub = container.listen(currencyProvider('USD'), (_, _) {});
        final notifier = container.read(currencyProvider('USD').notifier);
        const failure = AppException(AppErrorCode.rateUnavailable, 'offline');
        final quote50 = RateQuote(usd(50, olderThanLive), isCached: true);
        final quote55 = RateQuote(usd(55, olderThanLive), isCached: true);

        final saveA = notifier.quoteForSave(); // calls[1], newest
        service.calls[0].completeError(failure); // preview fails, superseded
        await Future<void>.delayed(Duration.zero); // build now waits on A
        final saveB = notifier.quoteForSave(); // calls[2], newest
        service.calls[2].complete(quote55);
        expect(await saveB, same(quote55));
        // A finishes last, superseded: returned to ITS caller only.
        if (aFails) {
          service.calls[1].completeError(failure);
          await expectLater(saveA, throwsA(same(failure)));
        } else {
          service.calls[1].complete(quote50);
          expect(await saveA, same(quote50));
        }
        await Future<void>.delayed(Duration.zero);
        expect(sub.read().hasError, isFalse);
        expect(sub.read().requireValue, same(quote55));
        sub.close();
      });
    }

    test('intentional refresh after a save quote shows the newest '
        'decision', () async {
      final (container, server, sub) = await pausedPreview();
      await store.cacheRates([usd(50, olderThanLive)]);
      final notifier = container.read(currencyProvider('USD').notifier);
      await notifier.quoteForSave();
      server.gate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await store.clearCurrencyCache();
      server.gate = null;
      await notifier.retry();
      expect(sub.read().requireValue.rate.rate, closeTo(54.2564, 0.001));
      sub.close();
    });

    test('refresh() bypasses fresh cache when online to stay Live, and falls back to Cached when offline without wiping cache', () async {
      final (container, server) = await setUpContainer();
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      final initial = await container.read(currencyProvider('USD').future);
      expect(initial.isCached, isFalse);
      expect(server.calls, 1);

      // Fresh cache now exists (< 24 h); explicit refresh() still hits Dio
      // and keeps the quote Live rather than flipping it to Cached.
      final notifier = container.read(currencyProvider('USD').notifier);
      await notifier.refresh();
      expect(server.calls, 2);
      expect(sub.read().requireValue.isCached, isFalse);

      // Go offline and refresh() -> attempts Dio, preserves cache, and
      // gracefully falls back to Cached.
      server.offline = true;
      await notifier.refresh();
      expect(server.calls, 3);
      expect(sub.read().hasValue, isTrue);
      expect(sub.read().requireValue.isCached, isTrue);
      expect(store.readCachedRate('USD'), isNotNull);

      // Back online -> refresh() returns Live again.
      server.offline = false;
      await notifier.refresh();
      expect(server.calls, 4);
      expect(sub.read().requireValue.isCached, isFalse);
      sub.close();
    });

    test('refresh() and retry() preserve previous RateQuote value while loading is in flight', () async {
      final (container, server) = await setUpContainer();
      final sub = container.listen(currencyProvider('USD'), (_, _) {});
      final previousQuote = await container.read(
        currencyProvider('USD').future,
      );
      expect(sub.read().value, same(previousQuote));

      // Gate the next network call so we can inspect in-flight loading state.
      final gate = Completer<void>();
      server.gate = gate;

      final notifier = container.read(currencyProvider('USD').notifier);
      final refreshFuture = notifier.refresh();
      final inFlight = sub.read();
      expect(inFlight.isLoading, isTrue);
      expect(inFlight.hasValue, isTrue);
      expect(inFlight.value, same(previousQuote));
      expect(inFlight.hasError, isFalse);

      gate.complete();
      await refreshFuture;
      expect(sub.read().isLoading, isFalse);
      expect(sub.read().hasValue, isTrue);

      // Also verify retry(forceRefresh: true) keeps previous value while loading.
      final retryGate = Completer<void>();
      server.gate = retryGate;
      final beforeRetry = sub.read().requireValue;
      final retryFuture = notifier.retry(forceRefresh: true);
      final retryInFlight = sub.read();
      expect(retryInFlight.isLoading, isTrue);
      expect(retryInFlight.value, same(beforeRetry));

      retryGate.complete();
      await retryFuture;
      expect(sub.read().isLoading, isFalse);
      expect(sub.read().hasValue, isTrue);
      sub.close();
    });
  });
}

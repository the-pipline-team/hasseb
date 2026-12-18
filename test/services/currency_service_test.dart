// test/services/currency_service_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T4 / P2-T5)
// Run with:  flutter test test/services/currency_service_test.dart
//
// No real internet is used. A fake Dio "adapter" plays the server: it either
// returns the JSON we give it or throws the network error we give it.

import 'dart:async';
import 'dart:convert';
import 'dart:math' show min;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/models/currency_rate.dart';
import 'package:hasseb/services/currency_service.dart';
import 'package:hasseb/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A real response recorded from https://open.er-api.com/v6/latest/EGP
/// on 15 Dec 2026 (only the fields we use, and only our currencies).
Map<String, dynamic> realResponse() => {
  'result': 'success',
  'time_last_update_unix': 1797292951,
  'base_code': 'EGP',
  'rates': <String, dynamic>{
    'EGP': 1,
    'USD': 0.018431,
    'EUR': 0.017147,
    'SAR': 0.069119,
    'AED': 0.067691,
    'GBP': 0.014336,
  },
};

/// Fake server. Give it [json] to answer 200, or [error] to fail.
/// [calls] counts requests, to prove when no request was made.
///
/// Extra knobs for the security tests (results.md §8):
/// - [raw] sends this exact text instead of `jsonEncode(json)`;
/// - [status] and [isRedirect] change the answer's status line;
/// - [gate]: the answer waits until the gate completes (to control order);
/// - [lastOptions] records what the service actually asked for.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({
    this.json,
    this.error,
    this.raw,
    this.status = 200,
    this.isRedirect = false,
    this.gate,
  });

  final Object? json;
  final DioExceptionType? error;
  final String? raw;
  final int status;
  final bool isRedirect;
  final Completer<void>? gate;
  int calls = 0;
  RequestOptions? lastOptions;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    lastOptions = options;
    if (gate != null) await gate!.future;
    if (error != null) {
      throw DioException(requestOptions: options, type: error!);
    }
    return ResponseBody.fromString(
      raw ?? jsonEncode(json),
      status,
      isRedirect: isRedirect,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// A server that answers 200 with the fixture, but reports that the answer
/// came from [finalUri] (what a followed redirect looks like to Dio).
class RedirectedAdapter extends FakeAdapter {
  RedirectedAdapter(this.finalUri) : super(json: realResponse());

  final Uri finalUri;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = await super.fetch(options, requestStream, cancelFuture);
    body.redirects = [RedirectRecord(302, 'GET', finalUri)];
    return body;
  }
}

/// Storage that counts cache writes and what was written (A10, A1).
class CountingStorage extends StorageService {
  CountingStorage(super.prefs);

  int writes = 0;
  final written = <CurrencyRate>[];

  @override
  Future<void> cacheRates(
    Iterable<CurrencyRate> newRates, {
    bool Function(CurrencyRate existing)? isReplaceable,
  }) async {
    writes++;
    written.addAll(newRates);
    await super.cacheRates(newRates, isReplaceable: isReplaceable);
  }
}

/// A server that fails the first [failures] requests, then answers [json].
class FlakyAdapter extends FakeAdapter {
  FlakyAdapter({required this.failures, super.json});

  final int failures;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (calls < failures) {
      calls++;
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

/// A server that rewrites the request's address before answering, with NO
/// redirect record (what a stray interceptor could do). A8.
class RewritingAdapter extends FakeAdapter {
  RewritingAdapter(this.path) : super(json: realResponse());

  final String path;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    options.path = path;
    return super.fetch(options, requestStream, cancelFuture);
  }
}

/// Storage whose cache writes always fail (a full or broken disk).
class FailingCacheStorage extends StorageService {
  FailingCacheStorage(super.prefs);

  @override
  Future<void> cacheRates(
    Iterable<CurrencyRate> newRates, {
    bool Function(CurrencyRate existing)? isReplaceable,
  }) async => throw const AppException(AppErrorCode.storageWrite, 'disk full');
}

late FakeAdapter adapter;

/// Builds the service with a fake server, an optional pre-filled cache,
/// and optionally a storage whose cache writes fail.
Future<CurrencyService> service({
  Object? json,
  DioExceptionType? error,
  List<CurrencyRate> cached = const [],
  bool failingCache = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.create();
  await storage.cacheRates(cached);
  final prefs = await SharedPreferences.getInstance();
  adapter = FakeAdapter(json: json, error: error);
  return CurrencyService(
    failingCache ? FailingCacheStorage(prefs) : storage,
    adapter: adapter,
    clock: () => testNow, // A10: no test depends on the real clock
  );
}

/// A USD quote at [time] with an easy-to-spot test rate.
CurrencyRate usdAt(DateTime time, {double rate = 50}) =>
    CurrencyRate(currencyCode: 'USD', rate: rate, timestamp: time);

/// The recorded response with a different publish time.
Map<String, dynamic> responseAt(DateTime time) =>
    realResponse()
      ..['time_last_update_unix'] = time.millisecondsSinceEpoch ~/ 1000;

/// The recorded fixture's publish time: 15 Dec 2026, 00:02:31 UTC.
final fixtureTime = DateTime.fromMillisecondsSinceEpoch(
  1797292951 * 1000,
  isUtc: true,
);

/// A fixed "now" for the security tests: the fixture is 12 h old.
final testNow = DateTime.utc(2026, 12, 15, 12);

/// A fresh store (empty mock preferences) pre-filled with [cached].
/// Several services can share it, like two screens in the app.
Future<StorageService> sharedStore([
  List<CurrencyRate> cached = const [],
]) async {
  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.create();
  await storage.cacheRates(cached);
  return storage;
}

/// A service on [storage] with its own fake server and a pinned clock.
CurrencyService serviceOn(StorageService storage, FakeAdapter server) =>
    CurrencyService(storage, adapter: server, clock: () => testNow);

/// parseRates with the pinned clock.
List<CurrencyRate> parse(Object? json) =>
    CurrencyService.parseRates(json, now: testNow);

Matcher throwsCode(AppErrorCode code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  group('parseRates', () {
    test('flips the rate: 0.018431 USD per EGP → 54.26 EGP per USD', () {
      final rates = parse(realResponse());
      final usd = rates.firstWhere((r) => r.currencyCode == 'USD');
      expect(usd.rate, closeTo(54.2564, 0.0001));
      expect(usd.toEgp(10), 542.56);
    });

    test('uses the API timestamp, not the phone clock', () {
      final rates = parse(realResponse());
      expect(
        rates.first.timestamp,
        DateTime.fromMillisecondsSinceEpoch(1797292951 * 1000, isUtc: true),
      );
    });

    test('returns every supported currency', () {
      final codes = parse(realResponse()).map((r) => r.currencyCode);
      expect(codes, CurrencyService.supportedCodes);
    });

    void expectMalformed(Object? json) => expect(
      () => parse(json),
      throwsA(
        isA<AppException>().having(
          (e) => e.code,
          'code',
          AppErrorCode.malformedResponse,
        ),
      ),
    );

    test('rejects a response that is not a JSON object', () {
      expectMalformed('<html>error</html>');
      expectMalformed(null);
    });

    test('rejects result = error', () {
      expectMalformed(realResponse()..['result'] = 'error');
    });

    test('rejects the wrong base currency', () {
      expectMalformed(realResponse()..['base_code'] = 'USD');
    });

    test('a bad rate skips only that currency', () {
      for (final bad in [0, -1, 'abc', null, 5e-324, 1e9]) {
        final json = realResponse();
        (json['rates'] as Map)['USD'] = bad;
        final codes = parse(json).map((r) => r.currencyCode);
        expect(codes, ['EUR', 'SAR', 'AED', 'GBP'], reason: 'USD = $bad');
      }
    });

    test('no valid rate at all → malformed', () {
      expectMalformed(realResponse()..['rates'] = <String, dynamic>{});
    });

    test('rejects a broken timestamp before building a date', () {
      final future = testNow.add(const Duration(days: 30));
      for (final bad in [
        future.millisecondsSinceEpoch ~/ 1000, // in the future
        10000000000000, // would crash DateTime with a RangeError
        0, // 1970
        -1, // 1969
        '1797292951', // a string, not a number
      ]) {
        expectMalformed(realResponse()..['time_last_update_unix'] = bad);
      }
    });
  });

  group('getRate', () {
    test('online → live rate, and it is saved to the cache', () async {
      final currency = await service(json: realResponse());
      final quote = await currency.getRate('usd');
      expect(quote.isCached, isFalse);
      expect(quote.rate.currencyCode, 'USD');

      final prefs = await SharedPreferences.getInstance();
      final cached = StorageService(prefs).readCachedRate('USD');
      expect(cached, quote.rate);
    });

    test(
      'offline with a cached rate → cached rate with its real time',
      () async {
        final saved = usdAt(DateTime.utc(2026, 12, 1));
        final currency = await service(
          error: DioExceptionType.connectionError,
          cached: [saved],
        );
        final quote = await currency.getRate('USD');
        expect(quote.isCached, isTrue);
        expect(quote.rate, saved);
      },
    );

    test('offline with empty cache → rateUnavailable, never a guess', () async {
      final currency = await service(error: DioExceptionType.connectionError);
      expect(
        () => currency.getRate('USD'),
        throwsCode(AppErrorCode.rateUnavailable),
      );
    });

    test('cached quote from the last 24 h → used with no request', () async {
      final recent = usdAt(testNow.subtract(const Duration(hours: 2)));
      final currency = await service(json: realResponse(), cached: [recent]);
      final quote = await currency.getRate('USD');
      expect(quote.rate, recent);
      expect(quote.isCached, isTrue);
      expect(adapter.calls, 0);
    });

    test('older live answer never beats a newer cached quote', () async {
      final old = DateTime.utc(2026, 12, 1);
      final newerCache = usdAt(old.add(const Duration(seconds: 1)));
      final currency = await service(
        json: responseAt(old),
        cached: [newerCache],
      );
      final quote = await currency.getRate('USD');
      expect(quote.rate, newerCache);
      expect(quote.isCached, isTrue);
    });

    test('newer live answer beats an older cached quote', () async {
      final old = DateTime.utc(2026, 12, 1);
      final olderCache = usdAt(old.subtract(const Duration(seconds: 1)));
      final currency = await service(
        json: responseAt(old),
        cached: [olderCache],
      );
      final quote = await currency.getRate('USD');
      expect(quote.isCached, isFalse);
      expect(quote.rate.rate, closeTo(54.2564, 0.0001));
    });

    test('malformed response with a cache → cached quote', () async {
      final saved = usdAt(DateTime.utc(2026, 12, 1));
      for (final bad in [
        '<html>captive portal</html>',
        realResponse()..['result'] = 'error',
        realResponse()..['time_last_update_unix'] = 10000000000000,
        realResponse()..['time_last_update_unix'] = 0,
      ]) {
        final currency = await service(json: bad, cached: [saved]);
        final quote = await currency.getRate('USD');
        expect(quote.rate, saved, reason: '$bad');
        expect(quote.isCached, isTrue);
      }
    });

    test('malformed response with empty cache → rateUnavailable', () async {
      final currency = await service(
        json: realResponse()..['time_last_update_unix'] = 10000000000000,
      );
      expect(
        () => currency.getRate('USD'),
        throwsCode(AppErrorCode.rateUnavailable),
      );
    });

    test('cache write fails → live rate is still returned', () async {
      final currency = await service(json: realResponse(), failingCache: true);
      final quote = await currency.getRate('USD');
      expect(quote.isCached, isFalse);
    });

    test('API drops GBP → USD still works, GBP is unavailable', () async {
      final json = realResponse();
      (json['rates'] as Map).remove('GBP');
      final currency = await service(json: json);
      expect((await currency.getRate('USD')).isCached, isFalse);
      expect(
        () => currency.getRate('GBP'),
        throwsCode(AppErrorCode.rateUnavailable),
      );
    });

    test(
      'unsupported currency (including EGP) → unsupportedCurrency',
      () async {
        final currency = await service(json: realResponse());
        for (final code in ['EGP', 'XYZ']) {
          expect(
            () => currency.getRate(code),
            throwsA(
              isA<AppException>().having(
                (e) => e.code,
                'code',
                AppErrorCode.unsupportedCurrency,
              ),
            ),
          );
        }
      },
    );
  });

  group('fetchRates error mapping', () {
    final cases = {
      DioExceptionType.connectionError: AppErrorCode.network,
      DioExceptionType.connectionTimeout: AppErrorCode.timeout,
      DioExceptionType.receiveTimeout: AppErrorCode.timeout,
      DioExceptionType.badResponse: AppErrorCode.server,
    };
    cases.forEach((dioType, appCode) {
      test('${dioType.name} → ${appCode.name}', () async {
        final currency = await service(error: dioType);
        expect(
          currency.fetchRates,
          throwsA(isA<AppException>().having((e) => e.code, 'code', appCode)),
        );
      });
    });
  });

  // ===========================================================================
  // Security controls (results.md §8.5). Clock pinned to [testNow].
  // ===========================================================================

  group('N1: cache is read again after the request', () {
    // Two services on ONE store, so N2's sharing cannot hide the race.
    // A's request is held; B finishes first and caches the 15 Dec fixture.

    /// A 1 Dec answer whose USD is 50 EGP (the API sends 1/50 = 0.02).
    Map<String, dynamic> oldAnswer() =>
        responseAt(DateTime.utc(2026, 12, 1))
          ..['rates'] = <String, dynamic>{'USD': 0.02};

    test('late older answer → the newer quote B cached, as cached', () async {
      final store = await sharedStore();
      final gate = Completer<void>();
      final a = serviceOn(store, FakeAdapter(json: oldAnswer(), gate: gate));
      final b = serviceOn(store, FakeAdapter(json: realResponse()));

      final slow = a.getRate('USD');
      final fast = await b.getRate('USD');
      expect(fast.isCached, isFalse);
      gate.complete();

      final quote = await slow;
      expect(quote.rate.rate, closeTo(54.2564, 0.0001));
      expect(quote.rate.timestamp, fixtureTime);
      expect(quote.isCached, isTrue);
      // The 1 Dec answer did not overwrite the newer cache either.
      expect(store.readCachedRate('USD')!.timestamp, fixtureTime);
    });

    test('late FAILED answer → the quote B cached, not unavailable', () async {
      final store = await sharedStore();
      final gate = Completer<void>();
      final a = serviceOn(
        store,
        FakeAdapter(error: DioExceptionType.connectionError, gate: gate),
      );
      final b = serviceOn(store, FakeAdapter(json: realResponse()));

      final slow = a.getRate('USD');
      await b.getRate('EUR');
      gate.complete();

      final quote = await slow;
      expect(quote.rate.rate, closeTo(54.2564, 0.0001));
      expect(quote.isCached, isTrue);
    });

    // A6: equal timestamps. The clock is 25 h after the fixture so the
    // stored quote is stale and a request is made.
    CurrencyService at25h(StorageService store, FakeAdapter server) =>
        CurrencyService(
          store,
          adapter: server,
          clock: () => fixtureTime.add(const Duration(hours: 25)),
        );

    test('equal timestamps, different rates → live wins, storage is '
        'replaced, offline and restart agree (S1)', () async {
      final store = await sharedStore([usdAt(fixtureTime)]);
      final quote = await at25h(
        store,
        FakeAdapter(json: realResponse()),
      ).getRate('USD');
      expect(quote.isCached, isFalse);
      expect(quote.rate.rate, closeTo(54.2564, 0.0001));
      final offline = await at25h(
        store,
        FakeAdapter(error: DioExceptionType.connectionError),
      ).getRate('USD');
      expect(offline.rate, quote.rate, reason: 'online and offline agree');
      final prefs = await SharedPreferences.getInstance();
      final afterRestart = await at25h(
        StorageService(prefs),
        FakeAdapter(error: DioExceptionType.connectionError),
      ).getRate('USD');
      expect(afterRestart.rate, quote.rate, reason: 'restart agrees');
    });

    test('equal timestamps, same quote → live', () async {
      final fixtureUsd = parse(realResponse())
          .firstWhere((r) => r.currencyCode == 'USD');
      final store = await sharedStore([fixtureUsd]);
      final quote = await at25h(
        store,
        FakeAdapter(json: realResponse()),
      ).getRate('USD');
      expect(quote.isCached, isFalse);
      expect(quote.rate, fixtureUsd);
    });
  });

  group('N2: overlapping calls share one request', () {
    test('USD and EUR together → exactly 1 request, both live', () async {
      final server = FakeAdapter(json: realResponse());
      final currency = serviceOn(await sharedStore(), server);
      final quotes = await Future.wait([
        currency.getRate('USD'),
        currency.getRate('EUR'),
      ]);
      expect(server.calls, 1);
      expect(quotes.every((q) => !q.isCached), isTrue);
    });

    test(
      'a shared failure reaches both callers; the next call retries',
      () async {
        final server = FakeAdapter(error: DioExceptionType.connectionError);
        final currency = serviceOn(await sharedStore(), server);
        final results = await Future.wait([
          currency
              .getRate('USD')
              .then<Object>((q) => q, onError: (Object e) => e),
          currency
              .getRate('EUR')
              .then<Object>((q) => q, onError: (Object e) => e),
        ]);
        expect(server.calls, 1);
        for (final r in results) {
          expect(
            r,
            isA<AppException>().having(
              (e) => e.code,
              'code',
              AppErrorCode.rateUnavailable,
            ),
          );
        }
        await expectLater(
          currency.getRate('USD'),
          throwsCode(AppErrorCode.rateUnavailable),
        );
        expect(server.calls, 2, reason: 'the failed future was cleared');
      },
    );

    test('fail, then a successful retry: 2 requests, 1 cache write', () async {
      SharedPreferences.setMockInitialValues({});
      final store = CountingStorage(await SharedPreferences.getInstance());
      final server = FlakyAdapter(failures: 1, json: realResponse());
      final currency = serviceOn(store, server);
      await expectLater(
        currency.getRate('USD'),
        throwsCode(AppErrorCode.rateUnavailable),
      );
      final quotes = await Future.wait([
        currency.getRate('USD'),
        currency.getRate('EUR'),
      ]);
      expect(server.calls, 2);
      expect(store.writes, 1, reason: 'one write for the shared request');
      expect(quotes.every((q) => !q.isCached), isTrue);
    });

    test('a failed cache write does not hide the shared live rate', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final server = FakeAdapter(json: realResponse());
      final currency = serviceOn(FailingCacheStorage(prefs), server);
      final quotes = await Future.wait([
        currency.getRate('USD'),
        currency.getRate('GBP'),
      ]);
      expect(server.calls, 1);
      expect(quotes.every((q) => !q.isCached), isTrue);
    });
  });

  group('N3: invalid cached quotes are never used', () {
    final invalid = {
      '400 days ahead': usdAt(testNow.add(const Duration(days: 400))),
      '20 h ahead (inside the network skew)': usdAt(
        testNow.add(const Duration(hours: 20)),
      ),
      '1 Jan 1970': usdAt(DateTime.utc(1970)),
      'rate 100,000,000, 2 h old': usdAt(
        testNow.subtract(const Duration(hours: 2)),
        rate: 100000000,
      ),
    };

    invalid.forEach((name, bad) {
      test('$name, online → live quote, never the bad value', () async {
        final server = FakeAdapter(json: realResponse());
        final currency = serviceOn(await sharedStore([bad]), server);
        final quote = await currency.getRate('USD');
        expect(quote.isCached, isFalse);
        expect(quote.rate.rate, closeTo(54.2564, 0.0001));
        expect(server.calls, 1, reason: 'an invalid entry is never "fresh"');
      });

      test('$name, offline → rateUnavailable, never the bad value', () async {
        final currency = serviceOn(
          await sharedStore([bad]),
          FakeAdapter(error: DioExceptionType.connectionError),
        );
        await expectLater(
          currency.getRate('USD'),
          throwsCode(AppErrorCode.rateUnavailable),
        );
      });
    });

    test(
      'a valid refresh replaces a 1970 entry; then offline → valid quote',
      () async {
        final store = await sharedStore([usdAt(DateTime.utc(1970))]);
        await serviceOn(
          store,
          FakeAdapter(json: realResponse()),
        ).getRate('USD');
        final quote = await serviceOn(
          store,
          FakeAdapter(error: DioExceptionType.connectionError),
        ).getRate('USD');
        expect(quote.isCached, isTrue);
        expect(quote.rate.timestamp, fixtureTime);
      },
    );

    test('isValidQuote edges', () {
      bool valid(DateTime t, [double rate = 50]) =>
          CurrencyService.isValidQuote(usdAt(t, rate: rate), testNow);
      expect(valid(testNow), isTrue);
      expect(valid(testNow.add(const Duration(seconds: 1))), isFalse);
      expect(valid(DateTime.utc(2020)), isTrue);
      expect(valid(DateTime.utc(2019, 12, 31, 23, 59, 59)), isFalse);
      expect(valid(testNow, 0.99), isFalse);
      expect(valid(testNow, 1000.01), isFalse);
      final cad = CurrencyRate(
        currencyCode: 'CAD',
        rate: 40,
        timestamp: testNow,
      );
      expect(CurrencyService.isValidQuote(cad, testNow), isFalse);
    });
  });

  group('N4: plausibility range 1–1,000 EGP per unit', () {
    List<String> codesWithUsd(num usd) {
      final json = realResponse();
      (json['rates'] as Map)['USD'] = usd;
      return CurrencyService.parseRates(
        json,
        now: testNow,
      ).map((r) => r.currencyCode).toList();
    }

    test('a flipped USD (54.26 sent instead of 0.0184) → only USD skipped', () {
      expect(codesWithUsd(54.26), ['EUR', 'SAR', 'AED', 'GBP']);
    });

    test('0.99 and 1,000.01 EGP rejected; 1 and 1,000 EGP accepted', () {
      expect(codesWithUsd(1 / 0.99), isNot(contains('USD')));
      expect(codesWithUsd(1 / 1000.01), isNot(contains('USD')));
      expect(codesWithUsd(1), contains('USD'));
      expect(codesWithUsd(1 / 1000), contains('USD'));
    });

    test('flipped live USD → cached USD, while EUR stays live', () async {
      final saved = usdAt(DateTime.utc(2026, 12, 1));
      final json = realResponse();
      (json['rates'] as Map)['USD'] = 54.26;
      final currency = serviceOn(
        await sharedStore([saved]),
        FakeAdapter(json: json),
      );
      final eur = await currency.getRate('EUR');
      expect(eur.isCached, isFalse);
      final quote = await currency.getRate('USD');
      expect(quote.rate, saved);
      expect(quote.isCached, isTrue);
    });
  });

  group('N5: one HTTPS address, no redirects, status 200 only', () {
    test('the request goes to https://open.er-api.com/v6/latest/EGP', () async {
      final server = FakeAdapter(json: realResponse());
      await serviceOn(await sharedStore(), server).fetchRates();
      final sent = server.lastOptions!;
      expect(sent.uri.toString(), 'https://open.er-api.com/v6/latest/EGP');
      expect(sent.followRedirects, isFalse);
      expect(sent.maxRedirects, 0);
      expect(sent.receiveDataWhenStatusError, isFalse);
      expect(sent.responseType, ResponseType.stream, reason: 'N7 limits');
    });

    Future<void> expectFetchCode(FakeAdapter server, AppErrorCode code) async {
      final currency = serviceOn(await sharedStore(), server);
      await expectLater(currency.fetchRates(), throwsCode(code));
    }

    test('301 → server', () async {
      await expectFetchCode(
        FakeAdapter(json: realResponse(), status: 301),
        AppErrorCode.server,
      );
    });

    test('201 and 204 → server (only 200 is success)', () async {
      await expectFetchCode(
        FakeAdapter(json: realResponse(), status: 201),
        AppErrorCode.server,
      );
      await expectFetchCode(
        FakeAdapter(raw: '', status: 204),
        AppErrorCode.server,
      );
    });

    test('a response from another address → server', () async {
      for (final url in [
        'http://open.er-api.com/v6/latest/EGP',
        'https://evil.example/v6/latest/EGP',
        'https://open.er-api.com:8443/v6/latest/EGP',
        'https://user@open.er-api.com/v6/latest/EGP',
      ]) {
        final currency = serviceOn(
          await sharedStore(),
          RedirectedAdapter(Uri.parse(url)),
        );
        await expectLater(
          currency.fetchRates(),
          throwsCode(AppErrorCode.server),
          reason: url,
        );
      }
    });

    test('200 flagged as a redirect → server', () async {
      await expectFetchCode(
        FakeAdapter(json: realResponse(), isRedirect: true),
        AppErrorCode.server,
      );
    });

    test(
      'raw HTML or truncated JSON labelled as JSON → malformedResponse',
      () async {
        for (final body in ['<html>secret</html>', '{"result":"success"', '']) {
          await expectFetchCode(
            FakeAdapter(raw: body),
            AppErrorCode.malformedResponse,
          );
        }
      },
    );

    test('500 with an HTML body → server, not unknown', () async {
      await expectFetchCode(
        FakeAdapter(raw: '<html>oops</html>', status: 500),
        AppErrorCode.server,
      );
    });

    test('raw HTML with a valid cache → the cached quote', () async {
      final saved = usdAt(DateTime.utc(2026, 12, 1));
      final currency = serviceOn(
        await sharedStore([saved]),
        FakeAdapter(raw: '<html>captive portal</html>'),
      );
      final quote = await currency.getRate('USD');
      expect(quote.rate, saved);
      expect(quote.isCached, isTrue);
    });
  });

  group('N6: error messages carry no response data or user input', () {
    test('a rejected timestamp is not repeated in the message', () {
      try {
        CurrencyService.parseRates(
          realResponse()..['time_last_update_unix'] = 10000000000000,
          now: testNow,
        );
        fail('should throw');
      } on AppException catch (e) {
        expect(e.toString(), isNot(contains('10000000000000')));
      }
    });

    test('the valid fixture timestamp is accepted (positive control)', () {
      expect(
        CurrencyService.parseRates(realResponse(), now: testNow),
        isNotEmpty,
      );
    });

    test('a broken body: no body text in the message, no cause', () async {
      final currency = serviceOn(
        await sharedStore(),
        FakeAdapter(raw: '<html>secret</html>'),
      );
      try {
        await currency.fetchRates();
        fail('should throw');
      } on AppException catch (e) {
        expect(e.toString(), isNot(contains('secret')));
        expect(e.cause, isNull);
      }
    });

    test('unsupported currency: the caller text is not echoed', () async {
      final currency = serviceOn(await sharedStore(), FakeAdapter());
      try {
        await currency.getRate('350 USD');
        fail('should throw');
      } on AppException catch (e) {
        expect(e.code, AppErrorCode.unsupportedCurrency);
        expect(e.toString(), isNot(contains('350')));
      }
    });
  });

  group('A1: a future live quote is returned but never stored', () {
    // Pinned noon; USD 50 from 1 Dec is the usable offline rate.
    final usable = usdAt(DateTime.utc(2026, 12, 1));

    for (final ahead in [
      const Duration(seconds: 1),
      const Duration(hours: 20),
      const Duration(hours: 24),
    ]) {
      test(
        'live +$ahead: USD live now, the 1 Dec rate kept for offline',
        () async {
          SharedPreferences.setMockInitialValues({});
          final store = CountingStorage(await SharedPreferences.getInstance());
          await store.cacheRates([usable]);
          store.written.clear();

          final quote = await serviceOn(
            store,
            FakeAdapter(json: responseAt(testNow.add(ahead))),
          ).getRate('USD');
          expect(quote.isCached, isFalse, reason: 'shown live');
          expect(store.written, isEmpty, reason: 'nothing future is stored');

          final offline = await serviceOn(
            store,
            FakeAdapter(error: DioExceptionType.connectionError),
          ).getRate('USD');
          expect(offline.rate, usable);
        },
      );
    }

    test('live beyond +24 h → rejected; the 1 Dec rate is used', () async {
      final store = await sharedStore([usable]);
      final quote = await serviceOn(
        store,
        FakeAdapter(
          json: responseAt(testNow.add(const Duration(hours: 24, seconds: 1))),
        ),
      ).getRate('USD');
      expect(quote.rate, usable);
      expect(quote.isCached, isTrue);
    });

    test('a refresh for EUR does not replace the stored USD', () async {
      final store = await sharedStore([usable]);
      final eur = await serviceOn(
        store,
        FakeAdapter(json: responseAt(testNow.add(const Duration(hours: 1)))),
      ).getRate('EUR');
      expect(eur.isCached, isFalse);
      final offline = await serviceOn(
        store,
        FakeAdapter(error: DioExceptionType.connectionError),
      ).getRate('USD');
      expect(offline.rate, usable);
    });

    test('a quote stored later, once its time has come', () async {
      final store = await sharedStore([usable]);
      final published = testNow.add(const Duration(hours: 1));
      // At noon: shown live, not stored.
      await serviceOn(
        store,
        FakeAdapter(json: responseAt(published)),
      ).getRate('USD');
      expect(store.readCachedRate('USD'), usable);
      // Two hours later the same answer is valid as cache and is stored.
      await CurrencyService(
        store,
        adapter: FakeAdapter(json: responseAt(published)),
        clock: () => testNow.add(const Duration(hours: 2)),
      ).getRate('USD');
      expect(store.readCachedRate('USD')!.timestamp, published);
    });
  });

  group('A8: the service uses only its own client', () {
    test('exact URI, no extra query, 5 s timeouts', () async {
      final server = FakeAdapter(json: realResponse());
      await serviceOn(await sharedStore(), server).fetchRates();
      final sent = server.lastOptions!;
      expect(sent.uri.toString(), 'https://open.er-api.com/v6/latest/EGP');
      expect(sent.queryParameters, isEmpty);
      expect(sent.connectTimeout, CurrencyService.connectTimeout);
      expect(sent.receiveTimeout, CurrencyService.receiveTimeout);
    });

    test('a request rewritten to another address (no redirect record) → '
        'server', () async {
      for (final path in [
        'http://open.er-api.com/v6/latest/EGP',
        'https://evil.example/v6/latest/EGP',
        'https://open.er-api.com:8443/v6/latest/EGP',
        'https://user@open.er-api.com/v6/latest/EGP',
      ]) {
        final currency = serviceOn(await sharedStore(), RewritingAdapter(path));
        await expectLater(
          currency.fetchRates(),
          throwsCode(AppErrorCode.server),
          reason: path,
        );
      }
    });
  });

  group('Review round 2: clock changes and saving', () {
    final usable = usdAt(DateTime.utc(2026, 12, 1));

    test('clock moved back 2 days during the request → the reply is '
        'rejected, nothing stored, the 1 Dec rate is used', () async {
      final store = await sharedStore([usable]);
      var now = testNow; // 15 Dec noon
      final gate = Completer<void>();
      final currency = CurrencyService(
        store,
        adapter: FakeAdapter(json: realResponse(), gate: gate),
        clock: () => now,
      );
      final pending = currency.getRate('USD');
      await Future<void>.delayed(Duration.zero);
      now = DateTime.utc(2026, 12, 13, 12); // clock moved backward
      gate.complete();
      final quote = await pending;
      expect(quote.rate, usable);
      expect(quote.isCached, isTrue);
      expect(store.readCachedRate('USD'), usable, reason: 'nothing stored');
      // And an immediate offline read still has the usable rate.
      final offline = await CurrencyService(
        store,
        adapter: FakeAdapter(error: DioExceptionType.connectionError),
        clock: () => now,
      ).getRate('USD');
      expect(offline.rate, usable);
    });

    test('clock moved back a little (reply still within skew) → shown live '
        'with isAheadOfClock, not stored', () async {
      final store = await sharedStore([usable]);
      var now = testNow;
      final gate = Completer<void>();
      final currency = CurrencyService(
        store,
        adapter: FakeAdapter(json: realResponse(), gate: gate),
        clock: () => now,
      );
      final pending = currency.getRate('USD');
      await Future<void>.delayed(Duration.zero);
      now = DateTime.utc(2026, 12, 14, 12); // fixture is ~12 h ahead now
      gate.complete();
      final quote = await pending;
      expect(quote.isCached, isFalse);
      expect(quote.isAheadOfClock, isTrue);
      expect(store.readCachedRate('USD'), usable);
    });

    test('normal live quote → isAheadOfClock false', () async {
      final quote = await serviceOn(
        await sharedStore(),
        FakeAdapter(json: realResponse()),
      ).getRate('USD');
      expect(quote.isAheadOfClock, isFalse);
    });

    test('forSave, future live quote, cache 14 days old → live with '
        'isAheadOfClock, never the old rate silently (reviewer #3)', () async {
      final store = await sharedStore([usable]);
      final forSave = await serviceOn(
        store,
        FakeAdapter(json: responseAt(testNow.add(const Duration(hours: 1)))),
      ).getRate('USD', forSave: true);
      expect(forSave.isCached, isFalse);
      expect(forSave.isAheadOfClock, isTrue, reason: 'form must confirm');
      expect(forSave.rate, isNot(usable));
    });

    test('forSave, future live quote, FRESH cache → the cache', () async {
      final fresh = usdAt(testNow.subtract(const Duration(hours: 2)));
      final store = await sharedStore([fresh]);
      final forSave = await serviceOn(
        store,
        FakeAdapter(json: responseAt(testNow.add(const Duration(hours: 1)))),
      ).getRate('USD', forSave: true);
      expect(forSave.rate, fresh);
      expect(forSave.isCached, isTrue);
    });

    test(
      'a slow clock: one request, then the session copy (reviewer #7)',
      () async {
        final store = await sharedStore();
        final server = FakeAdapter(
          json: responseAt(testNow.add(const Duration(hours: 1))),
        );
        final service = serviceOn(store, server);
        for (var i = 0; i < 5; i++) {
          final q = await service.getRate('USD');
          expect(q.isAheadOfClock, isTrue);
        }
        expect(server.calls, 1);
        expect(store.readCachedRate('USD'), isNull, reason: 'still not cached');
      },
    );

    test(
      'forSave with only a future live quote → live, flagged to confirm',
      () async {
        final forSave = await serviceOn(
          await sharedStore(),
          FakeAdapter(json: responseAt(testNow.add(const Duration(hours: 1)))),
        ).getRate('USD', forSave: true);
        expect(forSave.isCached, isFalse);
        expect(forSave.isAheadOfClock, isTrue);
      },
    );
  });

  group('S1: invalid stored entries are repaired by a refresh', () {
    final invalid = {
      '20 h ahead': usdAt(testNow.add(const Duration(hours: 20))),
      '400 days ahead': usdAt(testNow.add(const Duration(days: 400))),
      'rate 100,000,000, 2 h old': usdAt(
        testNow.subtract(const Duration(hours: 2)),
        rate: 100000000,
      ),
    };
    invalid.forEach((name, bad) {
      test('$name: an EUR refresh repairs USD; offline then gives the valid '
          'quote and never reverts later', () async {
        final store = await sharedStore([
          bad,
          usdAt(DateTime.utc(2026, 12, 1)).copyWithCode('EUR'),
        ]);
        await serviceOn(
          store,
          FakeAdapter(json: realResponse()),
        ).getRate('EUR');
        final usd = store.readCachedRate('USD')!;
        expect(usd.timestamp, fixtureTime, reason: 'bad entry replaced');
        // Offline now, and again after the clock passes the old bad time.
        for (final later in [testNow, testNow.add(const Duration(days: 401))]) {
          final offline = await CurrencyService(
            store,
            adapter: FakeAdapter(error: DioExceptionType.connectionError),
            clock: () => later,
          ).getRate('USD');
          expect(offline.rate, usd, reason: '$later');
        }
      });
    });

    test('a valid stored entry is never replaced by an older quote', () async {
      final newer = usdAt(testNow.subtract(const Duration(hours: 30)));
      final store = await sharedStore([newer]);
      await serviceOn(
        store,
        FakeAdapter(json: responseAt(DateTime.utc(2026, 12, 1))),
      ).getRate('EUR');
      expect(store.readCachedRate('USD'), newer);
    });
  });

  group('N7: response size and total time are limited', () {
    Future<AppException> fetchError(
      StreamAdapter server, {
      Duration? deadline,
    }) async {
      final service = CurrencyService(
        await sharedStore(),
        adapter: server,
        clock: () => testNow,
        responseDeadline: deadline,
      );
      try {
        await service.fetchRates();
      } on AppException catch (e) {
        return e;
      }
      fail('fetchRates should have failed');
    }

    test('a normal body in many small chunks is read', () async {
      final bytes = utf8.encode(jsonEncode(realResponse()));
      final server = StreamAdapter(
        Stream.fromIterable([
          for (var i = 0; i < bytes.length; i += 100)
            Uint8List.fromList(bytes.sublist(i, min(i + 100, bytes.length))),
        ]),
      );
      final service = CurrencyService(
        await sharedStore(),
        adapter: server,
        clock: () => testNow,
      );
      expect(await service.fetchRates(), isNotEmpty);
    });

    test(
      'a body over the limit is cut off: malformed, stream cancelled',
      () async {
        final chunk = Uint8List(64 * 1024);
        final controller = StreamController<Uint8List>();
        controller.onListen = () {
          for (var i = 0; i < 160; i++) {
            controller.add(chunk); // 10 MB offered
          }
        };
        final error = await fetchError(StreamAdapter(controller.stream));
        expect(error.code, AppErrorCode.malformedResponse);
        expect(error.message, 'Response is too large');
        await Future<void>.delayed(Duration.zero); // Dio cancels async
        expect(controller.hasListener, isFalse, reason: 'cancelled');
      },
    );

    test(
      'a declared Content-Length over the limit is refused unread',
      () async {
        final controller = StreamController<Uint8List>();
        final error = await fetchError(
          StreamAdapter(
            controller.stream,
            contentLength: CurrencyService.maxResponseBytes + 1,
          ),
        );
        expect(error.message, 'Response is too large');
        await Future<void>.delayed(Duration.zero); // Dio cancels async
        expect(controller.hasListener, isFalse, reason: 'connection released');
      },
    );

    test('exactly the limit is still read (then fails as JSON)', () async {
      final error = await fetchError(
        StreamAdapter(
          Stream.value(Uint8List(CurrencyService.maxResponseBytes)),
        ),
      );
      expect(error.message, 'Response is not valid JSON');
    });

    test('a trickling endless body hits the total deadline: timeout', () async {
      final controller = StreamController<Uint8List>();
      final ticker = Timer.periodic(
        const Duration(milliseconds: 5),
        (_) => controller.add(Uint8List(1)),
      );
      addTearDown(ticker.cancel);
      final error = await fetchError(
        StreamAdapter(controller.stream),
        deadline: const Duration(milliseconds: 60),
      );
      expect(error.code, AppErrorCode.timeout);
      await Future<void>.delayed(Duration.zero); // Dio cancels async
      expect(controller.hasListener, isFalse, reason: 'cancelled');
    });

    test('invalid UTF-8: malformed, no cause', () async {
      final error = await fetchError(
        StreamAdapter(Stream.value(Uint8List.fromList([0x7B, 0xFF, 0x7D]))),
      );
      expect(error.code, AppErrorCode.malformedResponse);
      expect(error.cause, isNull);
    });

    test('a connection lost mid-body: network error, no body text', () async {
      final controller = StreamController<Uint8List>();
      controller.onListen = () {
        controller.add(utf8.encode('{"result":"PRIVATE_PARTIAL'));
        controller.addError(const SocketExceptionLike());
      };
      final error = await fetchError(StreamAdapter(controller.stream));
      expect(error.code, AppErrorCode.network);
      expect(error.toString(), isNot(contains('PRIVATE_PARTIAL')));
    });
  });

  group(
    'R5-3: ambiguous Content-Length is a typed error, cache still used',
    () {
      final cases = {
        'two equal values': ['2', '2'],
        'two different values': ['2', '900000'],
        'not a number': ['abc'],
        'negative': ['-1'],
      };
      cases.forEach((name, lengths) {
        test('$name, no cache: rateUnavailable (an AppException)', () async {
          final controller = StreamController<Uint8List>();
          final service = CurrencyService(
            await sharedStore(),
            adapter: StreamAdapter(controller.stream, contentLengths: lengths),
            clock: () => testNow,
          );
          await expectLater(
            service.getRate('USD'),
            throwsA(
              isA<AppException>().having(
                (e) => e.code,
                'code',
                AppErrorCode.rateUnavailable,
              ),
            ),
          );
          await Future<void>.delayed(Duration.zero);
          expect(controller.hasListener, isFalse, reason: 'cancelled');
        });

        test('$name, stale cache: the cached quote', () async {
          final stale = usdAt(testNow.subtract(const Duration(days: 3)));
          final service = CurrencyService(
            await sharedStore([stale]),
            adapter: StreamAdapter(
              const Stream<Uint8List>.empty(),
              contentLengths: lengths,
            ),
            clock: () => testNow,
          );
          final quote = await service.getRate('USD');
          expect(quote.rate, stale);
          expect(quote.isCached, isTrue);
        });
      });

      test('fetchRates gives malformedResponse with a fixed message', () async {
        final service = CurrencyService(
          await sharedStore(),
          adapter: StreamAdapter(
            const Stream<Uint8List>.empty(),
            contentLengths: ['2', '2'],
          ),
          clock: () => testNow,
        );
        await expectLater(
          service.fetchRates(),
          throwsA(
            isA<AppException>()
                .having((e) => e.code, 'code', AppErrorCode.malformedResponse)
                .having(
                  (e) => e.message,
                  'message',
                  'Ambiguous Content-Length',
                ),
          ),
        );
      });
    },
  );

  group('R5-4: clearCache removes stored and in-memory quotes', () {
    test('a session quote (slow clock) is gone after clearCache', () async {
      final store = await sharedStore();
      final server = FakeAdapter(
        json: responseAt(testNow.add(const Duration(hours: 1))),
      );
      final service = serviceOn(store, server);
      await service.getRate('USD'); // session copy, not stored
      await service.clearCache();
      await service.getRate('USD');
      expect(server.calls, 2, reason: 'asked the API again, not memory');
    });

    test('stored quotes are removed', () async {
      final store = await sharedStore([usdAt(DateTime.utc(2026, 12, 14))]);
      await serviceOn(store, FakeAdapter(json: realResponse())).clearCache();
      expect(store.readCachedRates(), isEmpty);
    });
  });

  group('forceRefresh (manual refresh)', () {
    test(
      'bypasses a fresh cache when online, updates cache, and returns Live',
      () async {
        // Pre-populate cache with a fresh quote (< 24 h old) at the same
        // API publish timestamp to mirror ExchangeRate-API's daily cadence.
        final freshCached = usdAt(fixtureTime, rate: 50);
        final store = await sharedStore([freshCached]);
        final server = FakeAdapter(json: realResponse());
        final svc = serviceOn(store, server);

        // Default cache-first lookup skips network.
        final cachedQuote = await svc.getRate('USD');
        expect(cachedQuote.isCached, isTrue);
        expect(server.calls, 0);

        // forceRefresh bypasses fresh cache, calls Dio live, and returns Live.
        final liveQuote = await svc.getRate('USD', forceRefresh: true);
        expect(server.calls, 1);
        expect(liveQuote.isCached, isFalse);
        expect(liveQuote.rate.rate, closeTo(54.2564, 0.0001));
        expect(store.readCachedRate('USD')!.rate, closeTo(54.2564, 0.0001));
      },
    );

    test('falls back to existing fresh cache when offline without wiping cached data', () async {
      final freshCached = usdAt(fixtureTime, rate: 51.25);
      final store = await sharedStore([freshCached]);
      final server = FakeAdapter(error: DioExceptionType.connectionError);
      final svc = serviceOn(store, server);

      final fallback = await svc.getRate('USD', forceRefresh: true);
      expect(server.calls, 1);
      expect(fallback.isCached, isTrue);
      expect(fallback.rate, freshCached);
      expect(store.readCachedRate('USD'), freshCached);
    });

    test('throws rateUnavailable when offline with empty cache', () async {
      final store = await sharedStore();
      final server = FakeAdapter(error: DioExceptionType.connectionError);
      final svc = serviceOn(store, server);

      await expectLater(
        svc.getRate('USD', forceRefresh: true),
        throwsCode(AppErrorCode.rateUnavailable),
      );
      expect(server.calls, 1);
    });
  });
}

extension on CurrencyRate {
  CurrencyRate copyWithCode(String code) =>
      CurrencyRate(currencyCode: code, rate: rate, timestamp: timestamp);
}

/// A server whose body is any byte stream (status 200).
class StreamAdapter implements HttpClientAdapter {
  StreamAdapter(this.body, {this.contentLength, this.contentLengths});
  final Stream<Uint8List> body;
  final int? contentLength;

  /// Raw Content-Length values, for repeated or broken headers (R5-3).
  final List<String>? contentLengths;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody(
    body,
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      if (contentLength != null)
        Headers.contentLengthHeader: ['$contentLength']
      else
        Headers.contentLengthHeader: ?contentLengths,
    },
  );

  @override
  void close({bool force = false}) {}
}

/// Stands in for an I/O error raised by the connection mid-body.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}

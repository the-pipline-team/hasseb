// test/services/currency_service_test.dart
//
// Owner: P2 — Logic and Networking (task P2-T4 / P2-T5)
// Run with:  flutter test test/services/currency_service_test.dart
//
// No real internet is used. A fake Dio "adapter" plays the server: it either
// returns the JSON we give it or throws the network error we give it.

import 'dart:convert';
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
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({this.json, this.error});

  final Object? json;
  final DioExceptionType? error;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (error != null) {
      throw DioException(requestOptions: options, type: error!);
    }
    return ResponseBody.fromString(
      jsonEncode(json),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Storage whose cache writes always fail (a full or broken disk).
class FailingCacheStorage extends StorageService {
  FailingCacheStorage(super.prefs);

  @override
  Future<void> cacheRates(Iterable<CurrencyRate> newRates) async =>
      throw const AppException(AppErrorCode.storageWrite, 'disk full');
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
  final dio = Dio()..httpClientAdapter = adapter;
  return CurrencyService(
    failingCache ? FailingCacheStorage(prefs) : storage,
    dio: dio,
  );
}

/// A USD quote at [time] with an easy-to-spot test rate.
CurrencyRate usdAt(DateTime time, {double rate = 50}) =>
    CurrencyRate(currencyCode: 'USD', rate: rate, timestamp: time);

/// The recorded response with a different publish time.
Map<String, dynamic> responseAt(DateTime time) =>
    realResponse()
      ..['time_last_update_unix'] = time.millisecondsSinceEpoch ~/ 1000;

Matcher throwsCode(AppErrorCode code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  group('parseRates', () {
    test('flips the rate: 0.018431 USD per EGP → 54.26 EGP per USD', () {
      final rates = CurrencyService.parseRates(realResponse());
      final usd = rates.firstWhere((r) => r.currencyCode == 'USD');
      expect(usd.rate, closeTo(54.2564, 0.0001));
      expect(usd.toEgp(10), 542.56);
    });

    test('uses the API timestamp, not the phone clock', () {
      final rates = CurrencyService.parseRates(realResponse());
      expect(
        rates.first.timestamp,
        DateTime.fromMillisecondsSinceEpoch(1797292951 * 1000, isUtc: true),
      );
    });

    test('returns every supported currency', () {
      final codes = CurrencyService.parseRates(realResponse())
          .map((r) => r.currencyCode);
      expect(codes, CurrencyService.supportedCodes);
    });

    void expectMalformed(Object? json) => expect(
      () => CurrencyService.parseRates(json),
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
        final codes = CurrencyService.parseRates(json)
            .map((r) => r.currencyCode);
        expect(codes, ['EUR', 'SAR', 'AED', 'GBP'], reason: 'USD = $bad');
      }
    });

    test('no valid rate at all → malformed', () {
      expectMalformed(realResponse()..['rates'] = <String, dynamic>{});
    });

    test('rejects a broken timestamp before building a date', () {
      final future = DateTime.now().add(const Duration(days: 30));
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
      final recent = usdAt(
        DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      );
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
}

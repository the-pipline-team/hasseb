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
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter({this.json, this.error});

  final Object? json;
  final DioExceptionType? error;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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

Future<CurrencyService> service({Object? json, DioExceptionType? error}) async {
  SharedPreferences.setMockInitialValues({});
  final storage = await StorageService.create();
  final dio = Dio()..httpClientAdapter = FakeAdapter(json: json, error: error);
  return CurrencyService(storage, dio: dio);
}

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

    test('rejects a zero, negative, missing or out-of-range rate', () {
      for (final bad in [0, -1, 'abc', null, 5e-324, 1e9]) {
        final json = realResponse();
        (json['rates'] as Map)['USD'] = bad;
        expectMalformed(json);
      }
    });

    test('rejects a timestamp far in the future', () {
      final future = DateTime.now().add(const Duration(days: 30));
      expectMalformed(
        realResponse()
          ..['time_last_update_unix'] = future.millisecondsSinceEpoch ~/ 1000,
      );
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
        final saved = CurrencyRate(
          currencyCode: 'USD',
          rate: 50,
          timestamp: DateTime.utc(2026, 12, 1),
        );
        final currency = await service(error: DioExceptionType.connectionError);
        final prefs = await SharedPreferences.getInstance();
        await StorageService(prefs).cacheRate(saved);

        final quote = await currency.getRate('USD');
        expect(quote.isCached, isTrue);
        expect(quote.rate, saved);
      },
    );

    test('offline with empty cache → rateUnavailable, never a guess', () async {
      final currency = await service(error: DioExceptionType.connectionError);
      expect(
        () => currency.getRate('USD'),
        throwsA(
          isA<AppException>().having(
            (e) => e.code,
            'code',
            AppErrorCode.rateUnavailable,
          ),
        ),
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

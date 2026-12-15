// lib/services/currency_service.dart
//
// Owner: P2 — Logic and Networking (task P2-T4)
// Used by: P2's currencyProvider, P5 Add/Edit (foreign expense), P6 Settings.
//
// Gets real exchange rates from ExchangeRate-API's free open endpoint:
//   GET https://open.er-api.com/v6/latest/EGP
// No API key is needed, so there is no secret inside the app.
//
// The API answers "how much FOREIGN money is 1 EGP" (USD: 0.0184).
// Our CurrencyRate model stores the opposite: "how many EGP is 1 FOREIGN"
// (USD: 54.26). So every rate is flipped with 1 / value.
//
// RULES
// - Live rates are saved to the cache (P1's StorageService).
// - If the internet fails, the last cached rate is used, with its real time.
// - No live rate and no cache → AppException(rateUnavailable). We never guess.
// - EGP never comes here: P5 saves EGP expenses with Expense.egp (rate 1).
// - A cached rate published less than 24 h ago is used with no request:
//   the API only updates once a day, so asking again gives the same rate.
// - Each currency is checked on its own: if the API drops one currency,
//   the others still work.
// - ATTRIBUTION (required by the API's free terms): every screen that shows
//   a rate (P5 Add/Edit preview, P6 Settings) must show [attributionText]
//   as a link to [attributionUrl].

import 'package:dio/dio.dart';

import '../core/errors/app_exception.dart';
import '../models/currency_rate.dart';
import 'storage_service.dart';

/// A rate plus where it came from, so the UI can say "live" or "cached".
class RateQuote {
  const RateQuote(this.rate, {required this.isCached});

  final CurrencyRate rate;
  final bool isCached;
}

class CurrencyService {
  CurrencyService(this._storage, {Dio? dio}) : _dio = dio ?? _createDio();

  /// Foreign currencies the app offers. P5's form shows only these.
  static const List<String> supportedCodes = [
    'USD',
    'EUR',
    'SAR',
    'AED',
    'GBP',
  ];

  /// Required credit line for the free API. P5/P6 show it next to rates.
  static const String attributionText = 'Rates By Exchange Rate API';
  static const String attributionUrl = 'https://www.exchangerate-api.com';

  /// The API updates once a day, so a quote younger than this is current.
  static const Duration freshFor = Duration(hours: 24);

  final StorageService _storage;
  final Dio _dio;

  static Dio _createDio() => Dio(
    BaseOptions(
      baseUrl: 'https://open.er-api.com/v6/',
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
    ),
  );

  /// Returns the rate for [currencyCode]: live if possible, cached otherwise.
  Future<RateQuote> getRate(String currencyCode) async {
    final code = currencyCode.trim().toUpperCase();
    if (!supportedCodes.contains(code)) {
      throw AppException(
        AppErrorCode.unsupportedCurrency,
        'Currency $code is not supported',
      );
    }

    // 1. A cached quote from today's update is already the newest rate.
    final cached = _storage.readCachedRate(code);
    if (cached != null &&
        DateTime.now().difference(cached.timestamp) < freshFor) {
      return RateQuote(cached, isCached: true);
    }

    // 2. Ask the API. Offline or a bad response → fall back to the cache.
    CurrencyRate? live;
    AppException? failure;
    try {
      final rates = await fetchRates();
      try {
        await _storage.cacheRates(rates);
      } on AppException {
        // The cache is only a backup. A failed save must not hide a live rate.
      }
      for (final rate in rates) {
        if (rate.currencyCode == code) live = rate;
      }
    } on AppException catch (error) {
      failure = error;
    }

    // 3. Return whichever real quote is newer. A late, older live answer
    //    never beats a fresher cached one.
    if (live != null &&
        (cached == null || !cached.timestamp.isAfter(live.timestamp))) {
      return RateQuote(live, isCached: false);
    }
    if (cached != null) return RateQuote(cached, isCached: true);
    throw AppException(
      AppErrorCode.rateUnavailable,
      'No live or cached rate for $code',
      cause: failure,
    );
  }

  /// Calls the API and returns every valid supported rate.
  /// Throws [AppException] with a network code on any failure.
  ///
  /// UI code should call [getRate] instead: this method skips the cache.
  Future<List<CurrencyRate>> fetchRates() async {
    final Object? data;
    try {
      final response = await _dio.get<Object?>('latest/EGP');
      data = response.data;
    } on DioException catch (error, stackTrace) {
      throw AppException(
        _codeFor(error),
        'Rate request failed: ${error.type.name}',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return parseRates(data);
  }

  /// Turns the API JSON into CurrencyRate objects.
  /// Anything unexpected → AppException(malformedResponse). We never trust
  /// data from the internet blindly.
  static List<CurrencyRate> parseRates(Object? json) {
    if (json is! Map<String, dynamic> ||
        json['result'] != 'success' ||
        json['base_code'] != 'EGP') {
      throw _malformed('Unexpected response shape');
    }

    final unixSeconds = json['time_last_update_unix'];
    final rates = json['rates'];
    if (unixSeconds is! int || rates is! Map<String, dynamic>) {
      throw _malformed('Missing time_last_update_unix or rates');
    }

    // Check the number BEFORE building a DateTime: a huge value would crash
    // with a RangeError, and 0 or -1 would mean a fake date in 1970.
    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (unixSeconds < _earliestUnixSeconds ||
        unixSeconds > nowSeconds + const Duration(days: 1).inSeconds) {
      throw _malformed('Rate timestamp is out of range: $unixSeconds');
    }
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      unixSeconds * 1000,
      isUtc: true,
    );

    final result = <CurrencyRate>[];
    for (final code in supportedCodes) {
      final value = rates[code];
      if (value is! num || value <= 0) continue; // skip only this currency
      // Sanity range: 1 USD/EUR/SAR/AED/GBP is worth between 0.01 and
      // 10,000 EGP. Anything outside is a broken or tampered value.
      final egpPerUnit = 1 / value;
      if (!egpPerUnit.isFinite || egpPerUnit < 0.01 || egpPerUnit > 10000) {
        continue;
      }
      result.add(
        CurrencyRate(
          currencyCode: code,
          rate: egpPerUnit,
          timestamp: timestamp,
        ),
      );
    }

    if (result.isEmpty) throw _malformed('No valid supported rate');
    return result;
  }

  /// 1 January 2020. Older quotes cannot come from today's API.
  static const int _earliestUnixSeconds = 1577836800;

  static AppException _malformed(String message) =>
      AppException(AppErrorCode.malformedResponse, message);

  /// Maps Dio's error types to the app's shared error codes.
  static AppErrorCode _codeFor(DioException error) => switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => AppErrorCode.timeout,
    DioExceptionType.badResponse => AppErrorCode.server,
    DioExceptionType.connectionError => AppErrorCode.network,
    _ => AppErrorCode.unknown,
  };
}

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

  final StorageService _storage;
  final Dio _dio;

  static Dio _createDio() => Dio(
    BaseOptions(
      baseUrl: 'https://open.er-api.com/v6/',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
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

    final List<CurrencyRate> rates;
    try {
      rates = await fetchRates();
    } on AppException catch (error) {
      // Offline or API problem → fall back to the last real cached rate.
      final cached = _storage.readCachedRate(code);
      if (cached != null) return RateQuote(cached, isCached: true);
      throw AppException(
        AppErrorCode.rateUnavailable,
        'No live or cached rate for $code',
        cause: error,
      );
    }

    try {
      await _storage.cacheRates(rates);
    } on AppException {
      // The cache is only a backup. A failed save must not hide a live rate.
    }
    return RateQuote(
      rates.firstWhere((rate) => rate.currencyCode == code),
      isCached: false,
    );
  }

  /// Calls the API and returns every supported rate.
  /// Throws [AppException] with a network code on any failure.
  Future<List<CurrencyRate>> fetchRates() async {
    try {
      final response = await _dio.get<Object?>('latest/EGP');
      return parseRates(response.data);
    } on DioException catch (error, stackTrace) {
      throw AppException(
        _codeFor(error),
        'Rate request failed: ${error.type.name}',
        cause: error,
        stackTrace: stackTrace,
      );
    }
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

    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      unixSeconds * 1000,
      isUtc: true,
    );
    if (timestamp.isAfter(
      DateTime.now().toUtc().add(const Duration(days: 1)),
    )) {
      throw _malformed('Rate timestamp is in the future');
    }

    final result = <CurrencyRate>[];
    for (final code in supportedCodes) {
      final value = rates[code];
      if (value is! num || value <= 0) {
        throw _malformed('Bad or missing rate for $code');
      }
      // Sanity range: 1 USD/EUR/SAR/AED/GBP is worth between 0.01 and
      // 10,000 EGP. Anything outside is a broken or tampered response.
      final egpPerUnit = 1 / value;
      if (!egpPerUnit.isFinite || egpPerUnit < 0.01 || egpPerUnit > 10000) {
        throw _malformed('Rate for $code is out of range');
      }
      result.add(
        CurrencyRate(
          currencyCode: code,
          rate: egpPerUnit,
          timestamp: timestamp,
        ),
      );
    }
    return result;
  }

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

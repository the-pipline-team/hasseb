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
// - SECURITY (results.md §8, controls N1–N6):
//   N1 after every request the cache is read again, so a late answer never
//      beats a quote another request saved meanwhile;
//   N2 calls that overlap share ONE request;
//   N3 a CACHED quote is used only if [isValidQuote] (dated 2020…now,
//      plausible rate). A NETWORK quote may be up to [networkClockSkew]
//      ahead of the phone clock (a slow clock); it is returned live but
//      only written to the cache once it passes [isValidQuote] too;
//   N4 1 unit must be worth 1–1,000 EGP, else the quote is rejected;
//   N5 HTTPS to one fixed URL, no redirects, status 200 only, JSON decoded
//      here so a broken body is always `malformedResponse`;
//   N6 error messages never contain response data, rates or user input.
// - ATTRIBUTION (required by the API's free terms): every screen that shows
//   a rate (P5 Add/Edit preview, P6 Settings) must show [attributionText]
//   as a link to [attributionUrl].

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/errors/app_exception.dart';
import '../models/currency_rate.dart';
import 'storage_service.dart';

/// A rate plus where it came from, so the UI can say "live" or "cached".
/// [isCached] is true when the rate was read from local storage: either
/// within the 24 h window (no request), or because the request failed or
/// returned an older quote, possibly days later. Show `rate.timestamp`.
class RateQuote {
  const RateQuote(
    this.rate, {
    required this.isCached,
    this.isAheadOfClock = false,
  });

  final CurrencyRate rate;
  final bool isCached;

  /// True when this LIVE quote is dated after the phone clock (within
  /// [CurrencyService.networkClockSkew]): the phone clock is probably slow.
  /// Audit decision #1: show it with its real timestamp and a clock
  /// warning; before SAVING it, ask the user to confirm or retry.
  /// Such a quote is never written to the cache.
  final bool isAheadOfClock;
}

class CurrencyService {
  /// [adapter] and [clock] are for tests. [clock] defaults to the phone
  /// clock. A8: tests inject only the HTTP adapter, never a whole Dio, so
  /// no caller's base URL, query parameters, timeouts or interceptors can
  /// reach the rate request. The client is always this service's own.
  ///
  /// [responseDeadline] is for tests; defaults to [totalTimeout].
  CurrencyService(
    this._storage, {
    HttpClientAdapter? adapter,
    DateTime Function()? clock,
    Duration? responseDeadline,
  }) : _dio = _createDio(),
       _clock = clock ?? DateTime.now,
       _deadline = responseDeadline ?? totalTimeout {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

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

  /// N5: the one URL rates come from. Built from constants only.
  static final Uri endpoint = Uri.parse(
    'https://open.er-api.com/v6/latest/EGP',
  );

  /// N4: 1 unit of a supported currency is worth between these many EGP.
  /// Today's rates are about SAR 14 … GBP 70, so this leaves ~14× room both
  /// ways. It is a plausibility limit, not a fact about the provider:
  /// revisit it if the pound moves a lot.
  static const double minEgpPerUnit = 1;
  static const double maxEgpPerUnit = 1000;

  /// How far ahead of the phone clock a NETWORK timestamp may be (clock
  /// skew). Cached quotes get no such room: see [isValidQuote].
  static const Duration networkClockSkew = Duration(days: 1);

  final StorageService _storage;
  final Dio _dio;
  final DateTime Function() _clock;
  final Duration _deadline;

  /// N2: the request that is running now, shared by every caller.
  Future<List<CurrencyRate>>? _inFlight;

  /// Live quotes too far ahead of the clock to cache (A1), kept for this
  /// session only, with when they arrived (reviewer #7).
  final Map<String, ({CurrencyRate rate, DateTime fetchedAt})> _sessionLive =
      {};

  /// Timeouts for the rate request (also asserted by tests).
  static const Duration connectTimeout = Duration(seconds: 5);
  static const Duration receiveTimeout = Duration(seconds: 5);

  /// N7: the whole body must arrive within this time. [receiveTimeout]
  /// only limits the gap BETWEEN chunks, so a server trickling one byte
  /// every 4 s would never time out without it.
  static const Duration totalTimeout = Duration(seconds: 15);

  /// N7: the most bytes read from a response. The real body is ~5–10 KB;
  /// a captive portal, a broken proxy or a hostile server sending more is
  /// cut off here instead of filling the phone's memory.
  static const int maxResponseBytes = 256 * 1024;

  static Dio _createDio() => Dio(
    BaseOptions(connectTimeout: connectTimeout, receiveTimeout: receiveTimeout),
  );

  /// N3: may this quote be used as a CACHED rate at [now]?
  ///
  /// - one of [supportedCodes] (the N4 range only fits those);
  /// - published between 1 Jan 2020 and [now] (a cached quote "from the
  ///   future" is never used: it could otherwise beat every real answer);
  /// - rate inside the N4 range.
  static bool isValidQuote(CurrencyRate quote, DateTime now) {
    final t = quote.timestamp;
    return supportedCodes.contains(quote.currencyCode) &&
        !t.isBefore(_earliest) &&
        !t.isAfter(now) &&
        isPlausibleRate(quote.rate);
  }

  /// N4: is [egpPerUnit] inside [minEgpPerUnit]–[maxEgpPerUnit]?
  static bool isPlausibleRate(double egpPerUnit) =>
      egpPerUnit.isFinite &&
      egpPerUnit >= minEgpPerUnit &&
      egpPerUnit <= maxEgpPerUnit;

  /// Returns the rate for [currencyCode], cache-first:
  /// 1. a valid cached quote published less than 24 h ago (no request);
  /// 2. otherwise a live request;
  /// 3. otherwise (offline, bad answer, or an older answer) the newest
  ///    valid cached quote. No valid quote → AppException(rateUnavailable).
  /// Screens show `rate.timestamp` so the user sees how old the rate is.
  ///
  /// [forSave]: P5 passes true when it is about to freeze the rate into an
  /// expense (save, or a change of amount or currency). Then a live quote
  /// dated ahead of the phone clock is NOT preferred: a valid cached quote
  /// is returned instead if there is one; otherwise the live quote comes
  /// back with [RateQuote.isAheadOfClock] so the form asks to confirm.
  ///
  /// [forceRefresh]: skips the fresh-cache shortcut (steps 1 and 1b) and
  /// performs a live network request while keeping existing cached rates
  /// untouched as an offline fallback if the request fails.
  Future<RateQuote> getRate(
    String currencyCode, {
    bool forSave = false,
    bool forceRefresh = false,
  }) async {
    final code = currencyCode.trim().toUpperCase();
    if (!supportedCodes.contains(code)) {
      // N6: the caller's text is not echoed back.
      throw const AppException(
        AppErrorCode.unsupportedCurrency,
        'Unsupported currency code',
      );
    }

    if (!forceRefresh) {
      // 1. A valid cached quote from today's update is already the newest
      //    rate. Fresh only if 0 ≤ age < 24 h (N3). One clock reading.
      //    Only CONFIRMED storage (R7-2, R7-3, StorageService.loadCachedRate);
      //    the clock is read after that wait.
      final stored = await _storage.loadCachedRate(code);
      final before = _clock();
      final cached = stored != null && isValidQuote(stored, before)
          ? stored
          : null;
      if (cached != null) {
        final age = before.difference(cached.timestamp);
        if (!age.isNegative && age < freshFor) {
          return RateQuote(cached, isCached: true);
        }
      }

      // 1b. A live quote dated ahead of a slow phone clock is never cached
      //     (A1), so without this every lookup would hit the network. This
      //     session reuses it for [freshFor] after it arrived, still checked
      //     against the skew limit at each use (reviewer #7). Memory only.
      final session = _sessionLive[code];
      if (session != null) {
        final sinceFetch = before.difference(session.fetchedAt);
        final aheadBy = session.rate.timestamp.difference(before);
        if (!sinceFetch.isNegative &&
            sinceFetch < freshFor &&
            aheadBy <= networkClockSkew) {
          return RateQuote(
            session.rate,
            isCached: false,
            isAheadOfClock: session.rate.timestamp.isAfter(before),
          );
        }
      }
    }

    // 2. Ask the API (N2: one shared request).
    CurrencyRate? live;
    AppException? failure;
    try {
      final rates = await (_inFlight ??= _fetchAndCache().whenComplete(
        () => _inFlight = null,
      ));
      for (final rate in rates) {
        if (rate.currencyCode == code) live = rate;
      }
    } on AppException catch (error) {
      failure = error;
    } catch (error, stackTrace) {
      // Only AppException leaves getRate. Anything else from the request
      // still falls back to the cache below (R5-3).
      failure = AppException(
        AppErrorCode.unknown,
        'Rate request failed (${error.runtimeType})',
        stackTrace: stackTrace,
      );
    }

    // 3. N1: read the cache AGAIN, with ONE new clock reading for the whole
    //    decision. Another request may have saved a newer quote while we
    //    waited, or Settings may have cleared it.
    //    The stored read waits for queued cache writes (R7-3), so the clock
    //    is read after it.
    final again = await _storage.loadCachedRate(code);
    final after = _clock();
    final latest = again != null && isValidQuote(again, after) ? again : null;

    // Revalidate the live quote at selection time (review round 2: the clock
    // may have moved while the request was open). Beyond the skew limit →
    // not usable at all.
    if (live != null && live.timestamp.isAfter(after.add(networkClockSkew))) {
      live = null;
    }
    final liveAhead = live != null && live.timestamp.isAfter(after);
    // For a save, a live quote ahead of the clock is replaced by the cached
    // one only if that is still FRESH. An old cached rate is never frozen
    // silently: the live quote comes back with isAheadOfClock so the form
    // asks the user (reviewer #3: 54.26 previewed, 30.00 saved).
    if (forSave &&
        liveAhead &&
        latest != null &&
        after.difference(latest.timestamp) < freshFor) {
      return RateQuote(latest, isCached: true);
    }

    // 4. The newest timestamp wins; on a tie the live quote wins. Storage
    //    applies the same rule (S1: an equal-time different quote replaces
    //    the stored one), so what getRate returns now and what an offline
    //    lookup returns later agree (audit A6).
    if (live != null &&
        (latest == null || !latest.timestamp.isAfter(live.timestamp))) {
      return RateQuote(live, isCached: false, isAheadOfClock: liveAhead);
    }
    if (latest != null) return RateQuote(latest, isCached: true);
    throw AppException(
      AppErrorCode.rateUnavailable,
      'No live or cached rate',
      cause: failure,
    );
  }

  /// Settings → "clear saved rates" (R5-4). Removes the stored quotes AND
  /// this session's in-memory copies, so no cleared rate can come back from
  /// memory. A request already running is NOT cancelled: if it finishes
  /// after the clear, it stores the fresh rates it fetched, which is real
  /// data the user would get from the next lookup anyway. Callers should
  /// then invalidate currencyProvider so open previews reload.
  /// Throws [AppException] (storageWrite) if the stored copy could not be
  /// removed; the memory copies are cleared either way.
  Future<void> clearCache() async {
    _sessionLive.clear();
    await _storage.clearCurrencyCache();
  }

  /// One request plus one cache write, shared by overlapping callers (N2).
  ///
  /// A1: only quotes that are valid AS CACHE (not dated after "now") are
  /// written. A live quote up to [networkClockSkew] ahead (a slow phone
  /// clock) is still returned live, but it is NOT stored: storage keeps the
  /// newest timestamp, so a future quote would replace a usable older rate
  /// and then be unusable offline until its time comes.
  ///
  /// The clock is read AFTER the response arrives (review round 2: reading it
  /// before the await let a clock moved backward during the request store a
  /// quote far in its future).
  Future<List<CurrencyRate>> _fetchAndCache() async {
    final rates = await fetchRates();
    final now = _clock();
    final storable = [
      for (final rate in rates)
        if (isValidQuote(rate, now)) rate,
    ];
    for (final rate in rates) {
      if (!isValidQuote(rate, now)) {
        _sessionLive[rate.currencyCode] = (rate: rate, fetchedAt: now);
      } else {
        _sessionLive.remove(rate.currencyCode);
      }
    }
    try {
      if (storable.isNotEmpty) {
        // S1: an invalid stored entry (future date, absurd rate, …) is
        // replaced per currency even by an older valid quote.
        await _storage.cacheRates(
          storable,
          isReplaceable: (existing) => !isValidQuote(existing, now),
        );
      }
    } on AppException {
      // The cache is only a backup. A failed save must not hide a live rate.
    }
    return rates;
  }

  /// Calls the API and returns every valid supported rate.
  /// Throws [AppException] with a network code on any failure.
  ///
  /// UI code should call [getRate] instead: this method skips the cache.
  Future<List<CurrencyRate>> fetchRates() async {
    final Response<ResponseBody> response;
    // N7: cancelling Dio's body stream does NOT stop the download (its
    // wrapper has no onCancel); this token closes the connection.
    final cancel = CancelToken();
    try {
      // N5: absolute URL from a constant, so an injected Dio's baseUrl
      // cannot change it. No redirects, and only 200 counts as success.
      // The body is read as plain text and decoded below, so a broken body
      // never depends on Dio's JSON transformer.
      response = await _dio.getUri<ResponseBody>(
        endpoint,
        cancelToken: cancel,
        options: Options(
          // N7: a stream, so the size and total-time limits apply while
          // reading (ResponseType.plain would buffer everything first).
          responseType: ResponseType.stream,
          followRedirects: false,
          maxRedirects: 0,
          receiveDataWhenStatusError: false, // keep no error bodies
          validateStatus: (status) => status == 200,
        ),
      );
    } on DioException catch (error, stackTrace) {
      // Defense in depth: if a transformer ever decodes the body, its
      // FormatException carries the raw body, so it is never kept as cause.
      if (error.error is FormatException) {
        throw AppException(
          AppErrorCode.malformedResponse,
          'Response is not valid JSON',
          stackTrace: stackTrace,
        );
      }
      throw AppException(
        _codeFor(error),
        'Rate request failed: ${error.type.name}',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    // N5: the answer must come from the URL we asked, with no redirect.
    final realUri = response.realUri;
    if (response.isRedirect ||
        response.redirects.isNotEmpty ||
        realUri.scheme != 'https' ||
        realUri.host != endpoint.host ||
        realUri.userInfo.isNotEmpty ||
        realUri.port != 443) {
      cancel.cancel(); // never read a body from the wrong address
      throw const AppException(
        AppErrorCode.server,
        'Rate response came from an unexpected address',
      );
    }

    final List<int> body;
    try {
      body = await _readLimited(response, cancel);
    } on AppException {
      rethrow;
    } catch (error, stackTrace) {
      // R5-3, defense in depth: anything unexpected while reading becomes
      // a typed error (type only, no body text), so getRate can still fall
      // back to the cache. Only AppException may leave this service.
      cancel.cancel();
      throw AppException(
        AppErrorCode.malformedResponse,
        'Rate response could not be read (${error.runtimeType})',
        stackTrace: stackTrace,
      );
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(body));
    } on FormatException {
      // N6: no cause, because the FormatException carries the body.
      throw _malformed('Response is not valid JSON');
    }
    // The skew limit is checked against the clock NOW, after the response.
    return parseRates(json, now: _clock());
  }

  /// N7: reads the body, at most [maxResponseBytes], within [_deadline].
  /// A declared Content-Length over the limit is refused before reading.
  /// On any stop [cancel] closes the connection, so nothing keeps
  /// downloading in the background.
  Future<List<int>> _readLimited(
    Response<ResponseBody> response,
    CancelToken cancel,
  ) {
    // R5-3: read the header as a LIST. Dio's single-value accessor throws a
    // plain exception when a header repeats, which escaped getRate's
    // AppException handling and skipped the cached-rate fallback.
    // Several values (equal or not), or one that is not a whole number,
    // is an ambiguous length: refused.
    final lengths = response.headers[Headers.contentLengthHeader];
    int? declared;
    if (lengths != null && lengths.isNotEmpty) {
      declared = lengths.length == 1 ? int.tryParse(lengths.single) : null;
      if (declared == null || declared < 0) {
        cancel.cancel();
        return Future.error(_malformed('Ambiguous Content-Length'));
      }
    }
    final stream = response.data?.stream;
    if (stream == null) {
      cancel.cancel();
      return Future.error(_malformed('Empty response'));
    }
    if (declared != null && declared > maxResponseBytes) {
      cancel.cancel(); // release the connection without reading it
      return Future.error(_malformed('Response is too large'));
    }

    final done = Completer<List<int>>();
    final bytes = BytesBuilder(copy: false);
    late final StreamSubscription<List<int>> subscription;
    void fail(AppException error) {
      subscription.cancel();
      cancel.cancel();
      if (!done.isCompleted) done.completeError(error);
    }

    subscription = stream.listen(
      (chunk) {
        if (bytes.length + chunk.length > maxResponseBytes) {
          fail(_malformed('Response is too large'));
        } else {
          bytes.add(chunk);
        }
      },
      onError: (Object error, StackTrace stackTrace) => fail(
        AppException(
          error is DioException ? _codeFor(error) : AppErrorCode.network,
          'Rate response was interrupted',
          // Type only: a stream error must not carry partial body text.
          stackTrace: stackTrace,
        ),
      ),
      onDone: () {
        if (!done.isCompleted) done.complete(bytes.takeBytes());
      },
      cancelOnError: true,
    );
    return done.future.timeout(
      _deadline,
      onTimeout: () {
        subscription.cancel();
        cancel.cancel();
        throw const AppException(
          AppErrorCode.timeout,
          'Rate response took too long',
        );
      },
    );
  }

  /// Turns the API JSON into CurrencyRate objects.
  /// Anything unexpected → AppException(malformedResponse). We never trust
  /// data from the internet blindly. [now] defaults to the phone clock.
  static List<CurrencyRate> parseRates(Object? json, {DateTime? now}) {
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
    final nowSeconds = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    if (unixSeconds < _earliestUnixSeconds ||
        unixSeconds > nowSeconds + networkClockSkew.inSeconds) {
      // N6: fixed text, the raw number is not repeated.
      throw _malformed('Rate timestamp is out of range');
    }
    final timestamp = DateTime.fromMillisecondsSinceEpoch(
      unixSeconds * 1000,
      isUtc: true,
    );

    final result = <CurrencyRate>[];
    for (final code in supportedCodes) {
      final value = rates[code];
      if (value is! num || value <= 0) continue; // skip only this currency
      // N4: outside 1–1,000 EGP per unit is a broken, flipped or tampered
      // value. Skip only this currency.
      final egpPerUnit = 1 / value;
      if (!isPlausibleRate(egpPerUnit)) continue;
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
  static final DateTime _earliest = DateTime.fromMillisecondsSinceEpoch(
    _earliestUnixSeconds * 1000,
    isUtc: true,
  );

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

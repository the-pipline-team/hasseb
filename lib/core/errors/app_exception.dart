// lib/core/errors/app_exception.dart
//
// Owner: P1 — Core and Data (task P1-T2). P1 is the ONLY implementation owner.
// Consumers: P1 storage/providers, P2 currency service, and every page that
// shows an error state.
//
// One shared exception type for the whole app. Instead of each feature
// inventing its own error classes, everything that can fail throws an
// AppException with a [code]. UI code can then `switch` on the code to pick a
// message and decide whether to show a Retry button.
//
// P2 maps Dio failures to the network codes below. If P2 needs a new code,
// P2 proposes it to P1 (TASKS.md: "proposes changes only through P1").
//
// PURE DART — no Flutter imports.

/// What kind of failure happened.
enum AppErrorCode {
  // --- Local storage (P1) ---
  /// Device storage could not be opened or read.
  storageRead,

  /// Device storage could not be written.
  storageWrite,

  /// Stored data exists but is unreadable (bad JSON, wrong types).
  corruptData,

  /// Code tried to store something that breaks the data rules.
  invalidData,

  /// A requested record (e.g. an expense ID) does not exist.
  notFound,

  // --- Currency / network (P2) ---
  /// No internet connection or the server could not be reached.
  network,

  /// The request took too long.
  timeout,

  /// The server answered with an error status (4xx/5xx).
  server,

  /// The server answered, but the JSON was not in the expected shape.
  malformedResponse,

  /// The chosen API does not provide this currency.
  unsupportedCurrency,

  /// No live rate and no valid cached rate is available.
  rateUnavailable,

  // --- Anything else ---
  unknown,
}

/// The app's single exception type.
class AppException implements Exception {
  /// Creates an exception.
  ///
  /// - [message] is for developers and logs (English, technical is fine).
  /// - [cause] is the original error, kept for debugging.
  /// - [stackTrace] is where the original error happened.
  const AppException(this.code, this.message, {this.cause, this.stackTrace});

  /// Turns any caught error into an AppException.
  ///
  /// If [error] is already an AppException it is returned unchanged, so
  /// wrapping twice never hides the real code.
  ///
  /// Example:
  /// ```dart
  /// try { ... } catch (e, st) {
  ///   throw AppException.wrap(e, st, code: AppErrorCode.network);
  /// }
  /// ```
  factory AppException.wrap(
    Object error,
    StackTrace stackTrace, {
    AppErrorCode code = AppErrorCode.unknown,
    String message = 'Unexpected error',
  }) {
    if (error is AppException) return error;
    return AppException(code, message, cause: error, stackTrace: stackTrace);
  }

  final AppErrorCode code;
  final String message;
  final Object? cause;
  final StackTrace? stackTrace;

  /// True when trying again might succeed, so the UI can offer "Retry".
  /// Corrupt or invalid data will not fix itself by retrying.
  bool get isRetryable => switch (code) {
    AppErrorCode.storageRead ||
    AppErrorCode.storageWrite ||
    AppErrorCode.network ||
    AppErrorCode.timeout ||
    AppErrorCode.server ||
    AppErrorCode.rateUnavailable => true,
    _ => false,
  };

  /// A short, friendly sentence that pages can show to the user.
  /// Because the switch covers every code, adding a new code forces whoever
  /// adds it to write a message here too (the analyzer reports a gap).
  String get userMessage => switch (code) {
    AppErrorCode.storageRead => 'Could not read your saved data.',
    AppErrorCode.storageWrite => 'Could not save. Please try again.',
    AppErrorCode.corruptData =>
      'Some saved data was damaged and could not be loaded.',
    AppErrorCode.invalidData => 'This data is not valid.',
    AppErrorCode.notFound => 'This item no longer exists.',
    AppErrorCode.network => 'No internet connection.',
    AppErrorCode.timeout => 'The request took too long.',
    AppErrorCode.server => 'The rate service is having problems.',
    AppErrorCode.malformedResponse =>
      'The rate service sent an unexpected response.',
    AppErrorCode.unsupportedCurrency => 'This currency is not supported.',
    AppErrorCode.rateUnavailable => 'No exchange rate is available right now.',
    AppErrorCode.unknown => 'Something went wrong.',
  };

  /// Returns [AppException.userMessage] when [error] is an [AppException], or
  /// [fallback] otherwise. Keeps UI error handling consistent without exposing
  /// internal exception details or `toString()` text.
  static String friendlyMessage(
    Object error, {
    String fallback = 'Something went wrong.',
  }) {
    if (error is AppException) return error.userMessage;
    return fallback;
  }

  /// Safe for logs and crash reports (audit A4): prints the code, the
  /// developer [message] and only the TYPE of [cause]. The cause itself can
  /// hold raw stored JSON (expense titles and notes) or a network response,
  /// so its text is never included. Debuggers can still inspect [cause].
  @override
  String toString() {
    final causeText = cause == null ? '' : ' (cause: ${cause.runtimeType})';
    return 'AppException(${code.name}): $message$causeText';
  }
}

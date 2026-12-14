// lib/models/app_settings.dart
//
// Owner: P1 — Core and Data (task P1-T1)
// Consumers: P1 settings/theme providers, P2 cycle math, P3 route guard,
//            P4 onboarding, P6 Settings page.
//
// The user's persisted settings, stored under the SharedPreferences key
// `settings` (written by P1-T2).
//
// PURE DART — no Flutter imports. That is why the theme is stored as our own
// `AppThemeMode` enum instead of Flutter's `ThemeMode`: P2's cycle logic
// reads AppSettings and must not depend on Flutter. P1's `themeProvider`
// (P1-T5) maps AppThemeMode → ThemeMode with `toThemeMode()` in one place.

/// Theme preference chosen by the user. Mirrors Flutter's ThemeMode values.
enum AppThemeMode {
  system('system'),
  light('light'),
  dark('dark');

  const AppThemeMode(this.jsonValue);

  /// The exact string stored in JSON.
  final String jsonValue;

  String toJson() => jsonValue;

  /// Unknown or missing values fall back to `system`, the safest default.
  static AppThemeMode fromJson(Object? value) {
    for (final mode in AppThemeMode.values) {
      if (mode.jsonValue == value) return mode;
    }
    return AppThemeMode.system;
  }
}

/// Immutable user settings.
class AppSettings {
  /// Allowance day limits. Days 29–31 are excluded because February does not
  /// always have them, which would make the cycle start date ambiguous.
  static const int minAllowanceDay = 1;
  static const int maxAllowanceDay = 28;

  /// Creates settings and checks the rules.
  /// Throws [ArgumentError] for an invalid budget or allowance day.
  AppSettings({
    required this.monthlyBudget,
    required this.allowanceDay,
    required this.isOnboarded,
    this.themeMode = AppThemeMode.system,
  }) {
    // 0 is allowed only so the "not onboarded yet" defaults are valid.
    if (!monthlyBudget.isFinite || monthlyBudget < 0) {
      throw ArgumentError.value(
        monthlyBudget,
        'monthlyBudget',
        'Must be 0 or more',
      );
    }
    if (!isValidAllowanceDay(allowanceDay)) {
      throw ArgumentError.value(
        allowanceDay,
        'allowanceDay',
        'Must be between $minAllowanceDay and $maxAllowanceDay',
      );
    }
    // A user who finished onboarding must have a real budget.
    if (isOnboarded && monthlyBudget <= 0) {
      throw ArgumentError.value(
        monthlyBudget,
        'monthlyBudget',
        'Must be greater than 0 after onboarding',
      );
    }
  }

  /// Settings for a brand-new install: not onboarded, so P3's redirect guard
  /// sends the user to `/onboarding`.
  factory AppSettings.initial() =>
      AppSettings(monthlyBudget: 0, allowanceDay: 1, isOnboarded: false);

  /// Monthly budget in EGP.
  final double monthlyBudget;

  /// Day of the month (1–28) when the allowance arrives. Starts each cycle.
  final int allowanceDay;

  /// True after onboarding has been completed and saved.
  final bool isOnboarded;

  /// The single persisted theme value (TASKS.md: no separate theme setting).
  final AppThemeMode themeMode;

  /// Shared check used by the constructor and by P4's onboarding validation.
  static bool isValidAllowanceDay(int day) =>
      day >= minAllowanceDay && day <= maxAllowanceDay;

  /// Returns a copy with some fields replaced.
  AppSettings copyWith({
    double? monthlyBudget,
    int? allowanceDay,
    bool? isOnboarded,
    AppThemeMode? themeMode,
  }) {
    return AppSettings(
      monthlyBudget: monthlyBudget ?? this.monthlyBudget,
      allowanceDay: allowanceDay ?? this.allowanceDay,
      isOnboarded: isOnboarded ?? this.isOnboarded,
      themeMode: themeMode ?? this.themeMode,
    );
  }

  /// Reads settings from JSON. Throws [FormatException] for missing/invalid
  /// required fields. A missing or unknown `themeMode` falls back to system,
  /// so a corrupted theme value never blocks startup.
  factory AppSettings.fromJson(Map<String, dynamic> json) {
    try {
      return AppSettings(
        monthlyBudget: _readDouble(json, 'monthlyBudget'),
        allowanceDay: _readInt(json, 'allowanceDay'),
        isOnboarded: _readBool(json, 'isOnboarded'),
        themeMode: AppThemeMode.fromJson(json['themeMode']),
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid AppSettings: ${error.message}', json);
    }
  }

  Map<String, dynamic> toJson() => {
    'monthlyBudget': monthlyBudget,
    'allowanceDay': allowanceDay,
    'isOnboarded': isOnboarded,
    'themeMode': themeMode.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppSettings &&
          other.monthlyBudget == monthlyBudget &&
          other.allowanceDay == allowanceDay &&
          other.isOnboarded == isOnboarded &&
          other.themeMode == themeMode;

  @override
  int get hashCode =>
      Object.hash(monthlyBudget, allowanceDay, isOnboarded, themeMode);

  @override
  String toString() =>
      'AppSettings(budget: $monthlyBudget, '
      'allowanceDay: $allowanceDay, onboarded: $isOnboarded, '
      'theme: ${themeMode.jsonValue})';
}

// ---------------------------------------------------------------------------
// Private JSON readers (the leading `_` makes them visible only in this file).
//
// `jsonDecode` returns `Map<String, dynamic>`, so a field could be an int,
// double, String, null or anything else. Casting blindly
// (`json['amount'] as double`) crashes with an unclear TypeError and even
// fails on whole numbers (JSON `35` decodes to the int 35, not 35.0).
// Each reader returns the correct type or throws a FormatException that
// names the bad field. P1-T2 storage catches FormatException per record, so
// one broken expense never erases the rest of its month.
// ---------------------------------------------------------------------------

/// Reads a required number as a double. Accepts JSON ints (`35`) and
/// doubles (`35.5`); rejects NaN and Infinity.
double _readDouble(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('Field "$key" must be a finite number', value);
}

/// Reads a required whole number. `28.0` is accepted as 28; `28.5` is not.
int _readInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  if (value is double && value.isFinite && value == value.roundToDouble()) {
    return value.toInt();
  }
  throw FormatException('Field "$key" must be a whole number', value);
}

/// Reads a required boolean.
bool _readBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is bool) return value;
  throw FormatException('Field "$key" must be true or false', value);
}

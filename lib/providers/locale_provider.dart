import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import 'settings_provider.dart';

/// Derived view of [AppSettings.locale], defaulting to [AppLocale.en] while
/// settings are loading or failed. Rebuilds only when the locale changes.
final localeProvider = Provider<AppLocale>((ref) {
  return ref.watch(
    settingsProvider.select((s) => s.value?.locale ?? AppLocale.en),
  );
});

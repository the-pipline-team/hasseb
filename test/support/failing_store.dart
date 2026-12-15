// test/support/failing_store.dart
//
// Test support (audit 6/7): a SharedPreferences PLATFORM store that can
// refuse, throw, pause or fail reads, so tests drive the real
// SharedPreferences class above it. Restart = [useStore] again: a new
// SharedPreferences instance over the same platform data.

import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// The device's storage. Keys are app keys (without `flutter.`).
class FailingStore extends SharedPreferencesStorePlatform {
  final InMemorySharedPreferencesStore _disk =
      InMemorySharedPreferencesStore.empty();

  final Set<String> refuseSet = {}; // setValue returns false
  final Set<String> throwSet = {}; // setValue throws
  final Set<String> persistThenThrow = {}; // saved on disk, then throws
  final Set<String> refuseRemove = {};
  final Set<String> throwRemove = {};
  bool refuseAllWrites = false;
  bool failReads = false; // getAll throws (reload fails)
  int getAllCalls = 0; // how often storage was (re-)read
  /// A refused remove also makes the re-read that follows it fail.
  bool failReadsWhenRemoveRefused = false;

  /// setValue for these keys waits for the completer (a slow platform).
  final Map<String, Completer<void>> gates = {};

  static String _app(String key) => key.substring('flutter.'.length);

  void heal() {
    refuseSet.clear();
    throwSet.clear();
    persistThenThrow.clear();
    refuseRemove.clear();
    throwRemove.clear();
    refuseAllWrites = false;
    failReads = false;
    failReadsWhenRemoveRefused = false;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final gate = gates[_app(key)];
    if (gate != null) await gate.future;
    if (throwSet.contains(_app(key))) throw StateError('disk error');
    if (persistThenThrow.contains(_app(key))) {
      await _disk.setValue(valueType, key, value);
      throw StateError('disk error after write');
    }
    if (refuseAllWrites || refuseSet.contains(_app(key))) return false;
    return _disk.setValue(valueType, key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (throwRemove.contains(_app(key))) throw StateError('disk error');
    if (refuseAllWrites || refuseRemove.contains(_app(key))) {
      if (failReadsWhenRemoveRefused) failReads = true;
      return false;
    }
    return _disk.remove(key);
  }

  @override
  Future<bool> clear() => _disk.clear();

  @override
  Future<Map<String, Object>> getAll() async {
    getAllCalls++;
    if (failReads) throw StateError('read error');
    return _disk.getAll();
  }

  @override
  Future<Map<String, Object>> getAllWithParameters(
    GetAllParameters parameters,
  ) async {
    if (failReads) throw StateError('read error');
    return _disk.getAllWithParameters(parameters);
  }

  /// What is really stored, read directly from the platform.
  Future<Object?> stored(String key) async =>
      (await _disk.getAll())['flutter.$key'];
}

/// Makes [store] the device storage and drops the SharedPreferences
/// singleton, so the next `getInstance()` reads [store] like a cold start.
void useStore(FailingStore store) {
  SharedPreferences.resetStatic();
  SharedPreferencesStorePlatform.instance = store;
}

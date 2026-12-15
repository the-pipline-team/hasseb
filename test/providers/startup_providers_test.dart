// test/providers/startup_providers_test.dart
//
// P1-T3: storageProvider, initialLoadProvider, currencyServiceProvider,
// on the real SharedPreferences class over a platform store that can fail
// (test/support/failing_store.dart).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hasseb/core/constants/app_constants.dart';
import 'package:hasseb/core/errors/app_exception.dart';
import 'package:hasseb/providers/currency_provider.dart';
import 'package:hasseb/providers/initial_load_provider.dart';
import 'package:hasseb/providers/storage_provider.dart';

import '../support/failing_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FailingStore store;
  late ProviderContainer c;

  setUp(() {
    store = FailingStore();
    useStore(store);
    c = ProviderContainer.test();
  });

  /// Lets queued futures and microtasks run.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('first launch: storage opens once, startup has no warnings', () async {
    final state = await c.read(initialLoadProvider.future);
    expect(state.hasWarnings, isFalse);
    final storage = await c.read(storageProvider.future);
    expect(await c.read(storageProvider.future), same(storage));
  });

  test('storage cannot be opened → error at once, no automatic retry; '
      'Retry opens it', () async {
    store.failReads = true;
    await expectLater(
      c.read(initialLoadProvider.future),
      throwsA(
        isA<AppException>().having(
          (e) => e.code,
          'code',
          AppErrorCode.storageRead,
        ),
      ),
    );
    // Riverpod 3 would retry after 200 ms by default; nothing may happen.
    final reads = store.getAllCalls;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(store.getAllCalls, reads, reason: 'no automatic retry');
    expect(c.read(storageProvider).hasError, isTrue);
    expect(c.read(initialLoadProvider).hasError, isTrue);

    store.heal();
    c.read(initialLoadProvider.notifier).retry();
    expect((await c.read(initialLoadProvider.future)).hasWarnings, isFalse);
    expect(c.read(storageProvider).hasValue, isTrue);
  });

  test('Retry while storage is open keeps the SAME StorageService', () async {
    await c.read(initialLoadProvider.future);
    final storage = await c.read(storageProvider.future);
    c.read(initialLoadProvider.notifier).retry();
    await c.read(initialLoadProvider.future);
    expect(await c.read(storageProvider.future), same(storage));
  });

  group('warnings', () {
    /// A journal that fails validation → quarantined with a warning.
    Future<void> seedBadJournal() async {
      store.failReads = false;
      await store.setValue(
        'String',
        'flutter.${AppConstants.pendingWriteKey}',
        '{"not_a_month": []}',
      );
    }

    test('startup shows recovery warnings; acknowledge deletes backups and '
        'they do not come back on a reload', () async {
      await seedBadJournal();
      final state = await c.read(initialLoadProvider.future);
      expect(state.warnings.single.code, AppErrorCode.corruptData);
      final backup =
          '${AppConstants.backupKeyPrefix}${AppConstants.pendingWriteKey}';
      expect(await store.stored(backup), isNotNull);

      await c.read(initialLoadProvider.notifier).acknowledgeWarnings();
      expect(c.read(initialLoadProvider).requireValue.hasWarnings, isFalse);
      expect(await store.stored(backup), isNull);

      c.read(initialLoadProvider.notifier).retry(); // reload, same storage
      expect((await c.read(initialLoadProvider.future)).hasWarnings, isFalse);
    });

    test(
      'backups cannot be deleted → acknowledge throws, warnings stay',
      () async {
        await seedBadJournal();
        await c.read(initialLoadProvider.future);
        store.refuseRemove.add(
          '${AppConstants.backupKeyPrefix}${AppConstants.pendingWriteKey}',
        );
        await expectLater(
          c.read(initialLoadProvider.notifier).acknowledgeWarnings(),
          throwsA(isA<AppException>()),
        );
        expect(c.read(initialLoadProvider).requireValue.hasWarnings, isTrue);
      },
    );
  });

  group('currencyServiceProvider', () {
    test(
      'storage not open → typed error, never a second StorageService',
      () async {
        store.failReads = true;
        await expectLater(
          c.read(storageProvider.future),
          throwsA(isA<AppException>()),
        );
        expect(
          () => c.read(currencyServiceProvider),
          throwsA(isA<Object>()),
          reason: 'no service until storage is open',
        );
      },
    );

    test(
      'built on the app storage; rebuilt when storage is re-created',
      () async {
        await c.read(storageProvider.future);
        final first = c.read(currencyServiceProvider);
        expect(c.read(currencyServiceProvider), same(first));

        c.invalidate(storageProvider);
        expect(
          () => c.read(currencyServiceProvider),
          throwsA(isA<Object>()),
          reason: 'while the new storage opens, the old one is not used',
        );
        await c.read(storageProvider.future);
        await settle();
        expect(c.read(currencyServiceProvider), isNot(same(first)));
      },
    );
  });
}

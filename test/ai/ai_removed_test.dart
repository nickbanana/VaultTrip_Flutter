import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/ai_provider.dart';

void main() {
  late DateTime now;

  setUp(() {
    now = DateTime(2027, 2, 20, 12);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  /// 相當於重開 app
  ProviderContainer reopen() {
    final c = ProviderContainer(
      overrides: [aiClockProvider.overrideWithValue(() => now)],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<Set<String>> removed() => reopen().read(aiRemovedProvider.future);

  test('移除後記 7 天，過了就忘記', () async {
    await reopen().read(aiRemovedProvider.notifier).remove('a');
    now = now.add(const Duration(days: 6));
    await reopen().read(aiRemovedProvider.notifier).remove('b');
    expect(await removed(), {'a', 'b'});
    now = now.add(const Duration(days: 1, minutes: 1));
    expect(await removed(), {'b'});
    now = now.add(const Duration(days: 7));
    expect(await removed(), isEmpty);
  });

  test('復原只影響指定的，其他的期限不變', () async {
    final notifier = reopen().read(aiRemovedProvider.notifier);
    await notifier.remove('a');
    await notifier.remove('b');
    now = now.add(const Duration(days: 5));
    await reopen().read(aiRemovedProvider.notifier).restore(['a']);
    expect(await removed(), {'b'});
    now = now.add(const Duration(days: 3));
    expect(await removed(), isEmpty);
  });

  test('手機時間往回調：不會變成永遠記著', () async {
    await reopen().read(aiRemovedProvider.notifier).remove('a');
    now = now.subtract(const Duration(days: 365));
    expect(await removed(), isEmpty);
  });

  test('最多記 200 段，留最近的', () async {
    final notifier = reopen().read(aiRemovedProvider.notifier);
    for (var i = 0; i < 201; i++) {
      await notifier.remove('$i');
    }
    final keys = await removed();
    expect(keys, hasLength(200));
    expect(keys, isNot(contains('0')));
    expect(keys, contains('200'));
  });
}

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/search_provider.dart';
import 'package:vault_trip/utils/background.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';

class _FakeSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: '/unused', isLoading: false);
}

class _CountingStorage extends IoVaultStorage {
  _CountingStorage(super.rootPath);
  final List<String> _reads = [];

  /// 只算筆記（schema.yml 等不在快取範圍內）
  List<String> get reads => _reads.where((r) => r.endsWith('.md')).toList();
  void clearReads() => _reads.clear();

  @override
  Future<String> readString(String path) {
    _reads.add(path);
    return super.readString(path);
  }
}

void main() {
  test('重新解析只重讀修改時間或大小有變動的檔案', () async {
    final vault = await Directory.systemTemp.createTemp('vault_trip_cache');
    addTearDown(() => vault.delete(recursive: true));
    final old = DateTime.now().subtract(const Duration(hours: 1));
    Future<void> write(String name, String text, DateTime modified) async {
      final f = File(p.join(vault.path, name));
      await f.writeAsString(text);
      await f.setLastModified(modified);
    }

    await write('上野.md', '上野', old);
    await write('松江.md', '松江', old);

    final storage = _CountingStorage(vault.path);
    final container = ProviderContainer.test(
      overrides: [
        settingsProvider.overrideWith(_FakeSettings.new),
        vaultStorageProvider.overrideWith((ref) async => storage),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async =>
              File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
        ),
      ],
    );
    final notifier = container.read(parsedNotesProvider.notifier);
    Future<Set<String>> titles() async => (await container.read(
      parsedNotesProvider.future,
    )).notes.map((n) => n.title).toSet();

    expect(await titles(), {'上野', '松江'});
    expect(storage.reads.length, 2);

    // 沒有變動：不重讀
    storage.clearReads();
    await notifier.updateNotes();
    expect(storage.reads, isEmpty);
    expect(await titles(), {'上野', '松江'});

    // 只改一個檔案（大小與時間都變）、新增一個、刪除一個
    storage.clearReads();
    await write('上野.md', '上野（改）', old.add(const Duration(minutes: 5)));
    await write('新.md', '新', old);
    File(p.join(vault.path, '松江.md')).deleteSync();
    await notifier.updateNotes();
    expect(storage.reads.toSet(), {'上野.md', '新.md'});
    expect(await titles(), {'上野', '新'});
  });

  test('修改時間太接近讀檔時間的檔案，下次仍會重讀（時間解析度不足時的保護）', () async {
    final vault = await Directory.systemTemp.createTemp('vault_trip_cache2');
    addTearDown(() => vault.delete(recursive: true));
    File(p.join(vault.path, '剛寫.md')).writeAsStringSync('剛寫');

    final storage = _CountingStorage(vault.path);
    final container = ProviderContainer.test(
      overrides: [
        settingsProvider.overrideWith(_FakeSettings.new),
        vaultStorageProvider.overrideWith((ref) async => storage),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async =>
              File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
        ),
      ],
    );
    await container.read(parsedNotesProvider.future);
    storage.clearReads();
    await container.read(parsedNotesProvider.notifier).updateNotes();
    expect(storage.reads, ['剛寫.md']);
  });

  // 其他測試都在原本的 isolate 解析（見 flutter_test_config.dart），
  // 傳不進 isolate 的型別只有這裡抓得到
  test('範例旅途可以在真的背景 isolate 解析並建立搜尋索引', () async {
    debugRunBackgroundInline = false;
    addTearDown(() => debugRunBackgroundInline = true);
    final container = ProviderContainer.test(
      overrides: [
        settingsProvider.overrideWith(_FakeSettings.new),
        vaultStorageProvider.overrideWith(
          (ref) async => const IoVaultStorage('docs/sample-trip'),
        ),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async =>
              File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
        ),
      ],
    );
    final notes = await container.read(parsedNotesProvider.future);
    expect(notes.notes, isNotEmpty);
    expect(await container.read(searchIndexProvider.future), isNotEmpty);
  });
}

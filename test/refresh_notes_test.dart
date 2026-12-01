import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/template_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/states/settings_state.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  test('重新整理會重掃檔案，更新筆記清單、連結索引與筆記內容', () async {
    final vault = await Directory.systemTemp.createTemp('vault_trip_test');
    addTearDown(() => vault.delete(recursive: true));
    File note(String name) => File(p.join(vault.path, name));
    await note('上野.md').writeAsString('上野');
    await note('舊筆記.md').writeAsString('舊');

    final container = ProviderContainer.test(
      overrides: [
        settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
        templateProvider.overrideWith((ref) async => {}),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async => File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
        ),
      ],
    );
    Future<Set<String>> titles() async =>
        (await container.read(parsedNotesProvider.future)).notes
            .map((note) => note.title)
            .toSet();
    Future<String?> resolve(String link) async =>
        (await container.read(wikiLinkIndexProvider.future)).resolve(link);

    Future<String> content(String name) =>
        container.read(noteContentProvider(note(name).path).future);

    expect(await titles(), {'上野', '舊筆記'});
    expect(await content('上野.md'), '上野');
    expect(await resolve('松江'), isNull);
    expect(await resolve('舊筆記'), isNotNull);

    // 模擬 App 開啟期間 Syncthing 同步的變更
    await note('松江.md').writeAsString('松江');
    await note('舊筆記.md').delete();
    await note('上野.md').writeAsString('上野（已更新）');
    await container.read(parsedNotesProvider.notifier).updateNotes();

    expect(await titles(), {'上野', '松江'});
    expect(await content('上野.md'), '上野（已更新）');
    expect(await resolve('松江'), note('松江.md').path);
    expect(await resolve('舊筆記'), isNull);
  });
}

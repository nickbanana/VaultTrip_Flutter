import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/views/vault_browser/vault_browser_screen.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

class _FakeSettings extends SettingsNotifier {
  final String? vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

List<Override> _overrides(String? vaultPath) => [
  settingsProvider.overrideWith(() => _FakeSettings(vaultPath)),
];

void main() {
  late Directory vault;
  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_providers_test');
    addTearDown(() => vault.delete(recursive: true));
  });
  void write(String relative, [String content = 'x']) {
    final f = File(p.joinAll([vault.path, ...relative.split('/')]));
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(content);
  }

  group('vaultStorageProvider', () {
    test('有選資料夾：用 IoVaultStorage', () async {
      final container = ProviderContainer.test(
        overrides: _overrides(vault.path),
      );
      expect(
        await container.read(vaultStorageProvider.future),
        isA<IoVaultStorage>(),
      );
    });

    test('沒選資料夾：沒有內容的儲存層', () async {
      final container = ProviderContainer.test(overrides: _overrides(null));
      expect(
        await container.read(vaultStorageProvider.future),
        isA<NoVaultStorage>(),
      );
    });
  });

  group('allVaultFilesProvider', () {
    test('相對路徑、已排序，並略過隱藏檔與隱藏資料夾', () async {
      write('b.md');
      write('a.md');
      write('行程/D01.md');
      write('.hidden.md');
      write('.stversions/old.md');
      write('行程/.draft.md');

      final container = ProviderContainer.test(
        overrides: _overrides(vault.path),
      );
      expect(await container.read(allVaultFilesProvider.future), [
        'a.md',
        'b.md',
        '行程/D01.md',
      ]);
    });

    test('沒選資料夾：空清單', () async {
      final container = ProviderContainer.test(overrides: _overrides(null));
      expect(await container.read(allVaultFilesProvider.future), isEmpty);
    });
  });

  group('noteContentProvider', () {
    test('以相對路徑讀取內容', () async {
      write('行程/D01.md', '第一天');
      final container = ProviderContainer.test(
        overrides: _overrides(vault.path),
      );
      expect(
        await container.read(noteContentProvider('行程/D01.md').future),
        '第一天',
      );
    });

    test('檔案不存在：provider 進入錯誤狀態（由畫面顯示）', () async {
      final container = ProviderContainer.test(
        overrides: _overrides(vault.path),
      );
      await expectLater(
        container.read(noteContentProvider('沒有.md').future),
        throwsA(isA<VaultStorageException>()),
      );
    });
  });

  group('檔案瀏覽（VaultBrowserScreen）', () {
    // 真實的檔案 IO 不會跟著假時鐘前進；每一步 await 都要 pump 一次才會往下走
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    }

    testWidgets('列出資料夾與 .md（資料夾在前、依名稱排序、隱藏項目與其他檔案不顯示），可進入資料夾再返回', (
      tester,
    ) async {
      write('b筆記.md');
      write('A筆記.md');
      write('圖片.png');
      write('.hidden.md');
      write('行程/D01.md');
      write('行程/細項/x.md');
      write('.stversions/old.md');

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(vault.path),
          child: const MaterialApp(
            builder: legacyMaterialBridge,
            home: VaultBrowserScreen(),
          ),
        ),
      );
      await settle(tester);

      // 標題是旅途資料夾本身的名稱
      expect(find.text(p.basename(vault.path)), findsOneWidget);
      final names = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title as Text).data)
          .toList();
      expect(names, ['行程', 'A筆記.md', 'b筆記.md']);

      await tester.tap(find.text('行程'));
      await settle(tester);
      expect(find.text('行程'), findsOneWidget); // 標題變成資料夾名稱
      final inner = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title as Text).data)
          .toList();
      expect(inner, ['細項', 'D01.md']);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await settle(tester);
      expect(find.text(p.basename(vault.path)), findsOneWidget);
      expect(find.byType(ListTile), findsNWidgets(3));
    });
  });
}

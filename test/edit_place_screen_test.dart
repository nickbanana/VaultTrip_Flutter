import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/location/location_item_detail_screen.dart';

import 'support/sync_vault.dart';
import 'support/fakes.dart';

class _ReadOnlyStorage extends SyncVaultStorage {
  const _ReadOnlyStorage(super.rootPath);

  @override
  Future<void> writeString(String path, String content) async =>
      throw VaultStorageException(path, '沒有寫入權限');
}

class _TripReadOnlyStorage extends SyncVaultStorage {
  const _TripReadOnlyStorage(super.rootPath);

  @override
  Future<void> writeString(String path, String content) async =>
      path == 'trip.md'
      ? throw VaultStorageException(path, '沒有寫入權限')
      : await super.writeString(path, content);
}

/// 測試環境的預設實作沒有地面覆蓋層；地圖重建時會呼叫到
const _original =
    '## 🏨 住宿\n\n\n### 甲\n- 網址：\n- 地址：舊址\n- 經緯度：1.5, 2.5\n- 地圖ID：\n- 備註：\n\n\n## 🍜 美食推薦\n\n\n## 📝 備註\n';
const _name = '名稱（必填）';
const _coordinates = '座標或含座標的網址';

void main() {
  late Directory vault;
  late File file;

  setUp(() async {
    useFakeGoogleMaps();
    vault = await Directory.systemTemp.createTemp('vault_trip_edit_place_test');
    addTearDown(() => vault.delete(recursive: true));
    file = File('${vault.path}/list.md');
  });

  /// 開清單頁，點第 [index] 個叫 [name] 的景點進詳情頁
  Future<void> openDetail(
    WidgetTester tester, {
    String content = _original,
    String name = '甲',
    int index = 0,
    String? filter,
    List<Override>? overrides,
  }) async {
    file.writeAsStringSync(content);
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(builtInSchema).parse(filePath: 'list.md', content: content)
            as LocationNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
          ...?overrides,
          if (overrides == null) syncVaultOverride,
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: LocationDetailScreen(note: note),
        ),
      ),
    );
    await settle(tester);
    if (filter != null) {
      await tester.tap(find.widgetWithText(ChoiceChip, filter));
      await settle(tester, 5);
    }
    await tester.tap(find.widgetWithText(ListTile, name).at(index));
    await settle(tester);
  }

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(find.byTooltip('編輯'));
    await settle(tester);
  }

  Finder input(String label) => find.widgetWithText(TextField, label);
  String text(WidgetTester tester, String label) =>
      tester.widget<TextField>(input(label)).controller!.text;

  /// 儲存或刪除後等到回到清單
  Future<void> settleUntilList(WidgetTester tester) async {
    for (
      var i = 0;
      i < 200 && find.byType(LocationItemDetailScreen).evaluate().isNotEmpty;
      i++
    ) {
      await settle(tester, 1);
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await settle(tester);
  }

  Future<void> confirmDelete(WidgetTester tester, String button) async {
    await tester.tap(find.byTooltip('刪除'));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, button));
    await settle(tester);
  }

  testWidgets('預填現值；改地址只差該行，回到清單', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    expect(find.text('編輯景點'), findsOneWidget);
    expect(text(tester, _name), '甲');
    expect(text(tester, '地址'), '舊址');
    expect(text(tester, _coordinates), '1.5, 2.5');
    await tester.enterText(input('地址'), '新址');
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), _original.replaceFirst('舊址', '新址'));
    expect(find.byType(LocationDetailScreen), findsOneWidget);
    expect(find.text('已儲存「甲」'), findsOneWidget);
  });

  testWidgets('只加前後空白：檔案不變', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.enterText(input('地址'), '  舊址 ');
    final before = file.lastModifiedSync();
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), _original);
    expect(file.lastModifiedSync(), before);
  });

  testWidgets('換區塊', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await settle(tester);
    await tester.tap(find.text('🍜 美食推薦').last);
    await settle(tester);
    await save(tester);
    await settleUntilList(tester);
    final content = file.readAsStringSync();
    expect(content.indexOf('### 甲'), greaterThan(content.indexOf('## 🍜')));
    expect(find.widgetWithText(ExpansionTile, '🍜 美食推薦'), findsOneWidget);
    expect(find.widgetWithText(ExpansionTile, '🏨 住宿'), findsNothing);
  });

  const url =
      'https://www.google.com/maps/x/!3d35.1!4d139.2?query_place_id=ChIJ_n';

  testWidgets('只改網址：空的地圖ID被帶入，已有的座標不覆蓋', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.enterText(input('網址'), url);
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), contains('- 地圖ID：ChIJ_n'));
    expect(file.readAsStringSync(), contains('- 經緯度：1.5, 2.5'));
  });

  testWidgets('只改網址：空的座標被帶入', (tester) async {
    await openDetail(tester, content: '## 🏨 住宿\n### 甲\n- 網址：\n- 備註：\n');
    await openForm(tester);
    await tester.enterText(input('網址'), url);
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), contains('- 經緯度：35.1, 139.2'));
  });

  testWidgets('清空座標移除經緯度行', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.enterText(input(_coordinates), '');
    await save(tester);
    await settleUntilList(tester);
    expect(
      file.readAsStringSync(),
      _original.replaceFirst('- 經緯度：1.5, 2.5\n', ''),
    );
  });

  testWidgets('刪除：取消不動，確認後消失', (tester) async {
    await openDetail(tester);
    await confirmDelete(tester, '取消');
    expect(file.readAsStringSync(), _original);
    await confirmDelete(tester, '刪除');
    await settleUntilList(tester);
    expect(file.readAsStringSync(), isNot(contains('### 甲')));
    expect(find.widgetWithText(ListTile, '甲'), findsNothing);
    expect(find.text('已刪除「甲」'), findsOneWidget);
  });

  testWidgets('開詳情後檔案被改：顯示無法修改', (tester) async {
    await openDetail(tester);
    file.writeAsStringSync(_original.replaceFirst('舊址', '同步改的'));
    await openForm(tester);
    expect(find.textContaining('這個景點無法在此修改'), findsOneWidget);
    expect(find.text('編輯景點'), findsNothing);
  });

  testWidgets('寫入失敗保留表單', (tester) async {
    await openDetail(
      tester,
      overrides: [
        vaultStorageProvider.overrideWith(
          (ref) async => _ReadOnlyStorage(vault.path),
        ),
      ],
    );
    await openForm(tester);
    await tester.enterText(input('地址'), '新址');
    await save(tester);
    expect(find.textContaining('無法儲存'), findsOneWidget);
    expect(text(tester, '地址'), '新址');
    expect(file.readAsStringSync(), _original);
  });

  testWidgets('篩選下刪除相同內容的第二筆，刪到正確那一筆', (tester) async {
    const content =
        '## 🏨 住宿\n### 甲\n- [x] 已預約\n\n### 中\n- [ ] 已預約\n\n### 甲\n- [x] 已預約\n';
    await openDetail(tester, content: content, index: 1, filter: '已預約');
    await confirmDelete(tester, '刪除');
    await settleUntilList(tester);
    expect(
      file.readAsStringSync(),
      '## 🏨 住宿\n### 甲\n- [x] 已預約\n\n### 中\n- [ ] 已預約\n',
    );
  });

  testWidgets('編輯子清單備註後儲存，縮排與版面不變', (tester) async {
    const content = '## 🏨 住宿\n### 甲\n- 備註：\n  - 早上去\n';
    await openDetail(tester, content: content);
    await openForm(tester);
    await tester.enterText(input('備註'), '\n  - 早上去\n  - 帶護照');
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), '$content  - 帶護照\n');
  });

  group('改名與連結', () {
    late File trip;
    const itinerary = '- [[list#甲]]\n- [[list#甲|甲]]\n';

    Future<void> rename(
      WidgetTester tester, {
      List<Override>? overrides,
    }) async {
      trip = File('${vault.path}/trip.md')..writeAsStringSync(itinerary);
      await openDetail(tester, overrides: overrides);
      await openForm(tester);
      await tester.enterText(input(_name), '乙');
      await save(tester);
    }

    testWidgets('先問再改：景點與行程的連結一起換', (tester) async {
      await rename(tester);
      expect(find.text('會一起更新 1 份筆記裡的 2 個連結，原檔會先備份。'), findsOneWidget);
      expect(file.readAsStringSync(), _original);
      await tester.tap(find.byKey(const Key('place-rename-confirm')));
      await settle(tester);
      await settleUntilList(tester);
      expect(file.readAsStringSync(), contains('### 乙'));
      expect(trip.readAsStringSync(), '- [[list#乙]]\n- [[list#乙|乙]]\n');
      expect(find.text('已儲存「乙」'), findsOneWidget);
    });

    testWidgets('取消：什麼都不改，表單還在', (tester) async {
      await rename(tester);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await settle(tester);
      expect(file.readAsStringSync(), _original);
      expect(trip.readAsStringSync(), itinerary);
      expect(text(tester, _name), '乙');
    });

    testWidgets('有筆記沒改成：列出是哪一份', (tester) async {
      await rename(
        tester,
        overrides: [
          vaultStorageProvider.overrideWith(
            (ref) async => _TripReadOnlyStorage(vault.path),
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('place-rename-confirm')));
      await settle(tester);
      expect(find.textContaining('trip.md'), findsOneWidget);
      await tester.tap(find.byKey(const Key('place-rename-failed-ok')));
      await settleUntilList(tester);
      expect(file.readAsStringSync(), contains('### 乙'));
      expect(trip.readAsStringSync(), itinerary);
    });

    testWidgets('沒有連結的景點改名：不問直接存', (tester) async {
      await openDetail(tester);
      await openForm(tester);
      await tester.enterText(input(_name), '乙');
      await save(tester);
      await settleUntilList(tester);
      expect(file.readAsStringSync(), contains('### 乙'));
    });
  });

  group('提供給 AI', () {
    List<AiRequest> requests(WidgetTester tester) => tester
        .widget<AiProvideScreen>(find.byType(AiProvideScreen))
        .link
        .requests;

    testWidgets('景點頁帶這個景點', (tester) async {
      await openDetail(tester);
      await tester.tap(find.byKey(const Key('place-ai')));
      await settle(tester);
      expect(requests(tester), [const AiPlace('list', '甲')]);
    });

    testWidgets('清單頁帶這份清單', (tester) async {
      await openDetail(tester);
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.byKey(const Key('place-list-ai')));
      await settle(tester);
      expect(requests(tester), [const AiPlaces(list: 'list')]);
    });
  });
}

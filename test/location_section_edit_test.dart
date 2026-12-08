import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart'
    show sectionNotEditableMessage;
import 'package:vault_trip/views/location/location_detail_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _withNotes = '## 🏨 住宿\n\n\n### 甲飯店\n- 備註：\n\n## 📝 備註\n- 要訂位\n';
const _emptyNotes = '## 🏨 住宿\n\n\n### 甲飯店\n- 備註：\n\n## 📝 備註\n';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;
  late File list;

  setUp(() async {
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    for (final channel in [
      SystemChannels.platform_views,
      const MethodChannel('plugins.flutter.io/google_maps_0'),
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    vault = await Directory.systemTemp.createTemp('vault_trip_list_section');
    addTearDown(() => vault.delete(recursive: true));
    list = File('${vault.path}/list.md');
  });

  // 真實的檔案 IO 不會跟著假時鐘前進；每一步 await 都要 pump 一次才會往下走
  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> saveAndWait(WidgetTester tester) async {
    await tester.tap(find.byTooltip('儲存'));
    for (
      var i = 0;
      i < 300 && find.byTooltip('儲存').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  Future<void> openList(WidgetTester tester, String content) async {
    list.writeAsStringSync(content);
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(
              SchemaLoader().parse(schemaSource),
            ).parse(filePath: 'list.md', content: content)
            as LocationNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: LocationDetailScreen(note: note),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('編輯備註區塊：只動該區塊，回到清單頁看到新內容', (tester) async {
    await openList(tester, _withNotes);
    await tester.tap(find.byTooltip('編輯 📝 備註'));
    await waitFor(tester, find.byTooltip('儲存'));

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, '要訂位');
    await tester.enterText(field, '要訂位，週一休');
    await tester.pump();
    await saveAndWait(tester);

    expect(list.readAsStringSync(), _withNotes.replaceFirst('要訂位', '要訂位，週一休'));
    expect(find.textContaining('週一休'), findsOneWidget);
  });

  testWidgets('空的備註區塊也顯示，可以補內容', (tester) async {
    await openList(tester, _emptyNotes);
    expect(find.text('此區塊沒有內容。'), findsOneWidget);

    await tester.tap(find.byTooltip('編輯 📝 備註'));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.tap(find.byTooltip('顯示原文'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '- 新增');
    await tester.pump();
    await saveAndWait(tester);

    expect(
      list.readAsStringSync(),
      _emptyNotes.replaceFirst('## 📝 備註\n', '## 📝 備註\n\n- 新增\n'),
    );
  });

  testWidgets('放景點的區塊沒有區塊編輯鈕', (tester) async {
    await openList(tester, _withNotes);
    expect(find.byTooltip('編輯 🏨 住宿'), findsNothing);
    expect(find.byTooltip('編輯 📝 備註'), findsOneWidget);
  });

  testWidgets('同名備註出現多次：不開編輯畫面、檔案不動', (tester) async {
    final twin = '$_withNotes\n## 📝 備註\n- 乙\n';
    await openList(tester, twin);
    await tester.tap(find.byTooltip('編輯 📝 備註').first);
    await settle(tester);
    expect(find.text('這個區塊在檔案裡出現多次，請到 Obsidian 修改'), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
    expect(list.readAsStringSync(), twin);
  });

  testWidgets('開啟前內容被改過：提示並不開編輯畫面', (tester) async {
    await openList(tester, _withNotes);
    list.writeAsStringSync(_withNotes.replaceFirst('📝 備註', '📝 別的'));
    await tester.tap(find.byTooltip('編輯 📝 備註'));
    await settle(tester);
    expect(find.text(sectionNotEditableMessage), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
  });
}

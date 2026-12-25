/// 編輯單日的測試共用的旅途資料夾與開畫面步驟
/// （edit_day_screen_test、edit_day_item_test、edit_day_timeline_test）
library;

import 'dart:io';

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
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

import 'sync_vault.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const editDayTrip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n### 📆 2025/10/19（日）\n- 休息\n\n\n## 📎 備註\n\n手寫\n';
const _list = '## 🏨 住宿\n\n\n### 甲飯店\n- 備註：\n';
const editDay1 = '編輯 📆 2025/10/18（六）';

final _schemaSource = File(
  'assets/schemas/trip_schema_v1.yml',
).readAsStringSync();
late Directory _vault;

/// 旅途資料夾裡的行程筆記，每個測試重建
late File trip;

/// 在 main() 開頭呼叫：每個測試前建立暫存的旅途資料夾
void setUpEditDayVault() {
  setUp(() async {
    _vault = await Directory.systemTemp.createTemp('vault_trip_edit_day_test');
    addTearDown(() => _vault.delete(recursive: true));
    trip = File('${_vault.path}/trip.md')..writeAsStringSync(editDayTrip);
    File('${_vault.path}/list.md').writeAsStringSync(_list);
  });
}

/// 按儲存，等到編輯畫面真的關閉
Future<void> saveAndWait(WidgetTester tester) async {
  await tester.tap(find.byTooltip('儲存'));
  for (var i = 0; i < 300 && find.byTooltip('儲存').evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

Future<void> openDetail(
  WidgetTester tester, {
  String content = editDayTrip,
}) async {
  trip.writeAsStringSync(content);
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final note =
      SchemaParser(
            SchemaLoader().parse(_schemaSource),
          ).parse(filePath: 'trip.md', content: content)
          as ItineraryNote;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        syncVaultOverride,
        settingsProvider.overrideWith(() => _FakeSettings(_vault.path)),
        builtInSchemaSourceProvider.overrideWith((ref) async => _schemaSource),
      ],
      child: MaterialApp(
        builder: legacyMaterialBridge,
        home: ItineraryDetailScreen(note: note),
      ),
    ),
  );
  await settle(tester);
}

/// 開行程頁，再進第一天的單日頁，時間軸縮放選「小」（每小時 56，方便算拖曳距離）。
/// 項目層級的編輯（點項目、點空白新增、拖曳、調時長）都在單日頁。
Future<void> openDayPage(
  WidgetTester tester, {
  String content = editDayTrip,
}) async {
  await openDetail(tester, content: content);
  await tester.tap(find.byKey(const Key('open-day-0')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('day-zoom')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('day-zoom-0')));
  await tester.pumpAndSettle();
}

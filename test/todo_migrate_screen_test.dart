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

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
    '## ✅ 待辦事項\n\n- [ ] 原有的待辦\n\n'
    '## 🛍️ 購物/代購事項\n\n- [ ] 買藥妝\n  - 要買 A\n- [x] 買伴手禮\n\n'
    '## 📎 備註\n\n- [ ] 帶護照\n\n手寫\n';

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_todo_migrate');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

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

  Future<void> open(WidgetTester tester, {String? content}) async {
    if (content != null) trip.writeAsStringSync(content);
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final schema = SchemaLoader().parse(builtIn);
    final note =
        SchemaParser(
              schema,
            ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: ItineraryDetailScreen(note: note),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('migrate-todos')));
    await waitFor(tester, find.byKey(const Key('migrate-item-0')));
    await tester.pumpAndSettle();
  }

  List<File> backups() {
    final dir = Directory('${vault.path}/.vault_trip/backups');
    if (!dir.existsSync()) return [];
    return dir.listSync(recursive: true).whereType<File>().toList();
  }

  testWidgets('有其他區塊的核取項目：顯示搬入按鈕與數量', (tester) async {
    await open(tester);
    expect(find.text('從其他區塊搬入（3）'), findsOneWidget);
  });

  testWidgets('沒有可搬的項目：不顯示按鈕', (tester) async {
    await open(
      tester,
      content: _trip
          .replaceFirst('- [ ] 買藥妝\n  - 要買 A\n- [x] 買伴手禮\n', '- 買藥妝\n')
          .replaceFirst('- [ ] 帶護照', '- 帶護照'),
    );
    expect(find.byKey(const Key('migrate-todos')), findsNothing);
  });

  testWidgets('預設都不選；選到的才搬，先備份原檔；搬完按鈕數量減少', (tester) async {
    await open(tester);
    await openSheet(tester);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('migrate-confirm')))
          .onPressed,
      isNull,
    );
    expect(find.text('含 1 個子項目'), findsOneWidget);
    await tester.tap(find.byKey(const Key('migrate-item-0'))); // 買藥妝
    await tester.tap(find.byKey(const Key('migrate-item-2'))); // 帶護照
    await tester.pump();
    expect(find.text('搬入（2）'), findsOneWidget);
    await tester.tap(find.byKey(const Key('migrate-confirm')));
    // 寫入與重新載入是真實的檔案 IO；等完成的提示出現
    await waitFor(tester, find.textContaining('已搬入 2 項待辦'));
    await tester.pumpAndSettle();

    expect(
      trip.readAsStringSync(),
      '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
      '## ✅ 待辦事項\n\n- [ ] 原有的待辦\n- [ ] 買藥妝\n  - 要買 A\n- [ ] 帶護照\n\n'
      '## 🛍️ 購物/代購事項\n\n- [x] 買伴手禮\n\n'
      '## 📎 備註\n\n手寫\n',
    );
    // 原檔備份在隱藏資料夾
    final saved = backups();
    expect(saved, hasLength(1));
    expect(saved.single.path, endsWith('/trip.md'));
    expect(saved.single.readAsStringSync(), _trip);
    // 重新開啟行程頁（用最新的檔案）：只剩一個候選
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.text('從其他區塊搬入（1）'), findsOneWidget);
  });

  testWidgets('整個區塊全選', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('migrate-all-0')));
    await tester.pump();
    expect(find.text('搬入（2）'), findsOneWidget);
    // 再按一次取消全選
    await tester.tap(find.byKey(const Key('migrate-all-0')));
    await tester.pump();
    expect(find.text('搬入（0）'), findsOneWidget);
  });

  testWidgets('取消：不改檔、不備份', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('migrate-item-0')));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(trip.readAsStringSync(), _trip);
    expect(backups(), isEmpty);
  });

  testWidgets('面板開著時原位置被改過：整個中止，不改檔、不留備份', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('migrate-item-0')));
    await tester.tap(find.byKey(const Key('migrate-item-2')));
    await tester.pump();
    final changed = _trip.replaceFirst('帶護照', '帶護照與簽證');
    trip.writeAsStringSync(changed);
    await tester.tap(find.byKey(const Key('migrate-confirm')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(find.textContaining('已變更'), findsOneWidget);
    expect(trip.readAsStringSync(), changed);
    expect(backups(), isEmpty);
  });
}

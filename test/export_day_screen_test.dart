import 'support/l10n.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/file_saver_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/share/note_sharer.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/export/export_day_screen.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';

import 'support/sync_vault.dart';
import 'support/fakes.dart';

class _FakeSharer implements NoteSharer {
  final texts = <String>[];

  @override
  Future<bool> shareText(String markdown, {required String title}) async {
    texts.add(markdown);
    return true;
  }

  @override
  Future<bool> shareFile(String markdown, {required String fileName}) async =>
      true;

  final pdfs = <Uint8List>[];

  @override
  Future<bool> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async {
    pdfs.add(bytes);
    return true;
  }
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n'
    '- 08:00 早餐 **好吃**\n- 午餐 [菜單](https://example.com/menu)\n'
    '  - 花費：1200 午餐\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final saved = <(String, String, int)>[];
  setUp(saved.clear);

  testWidgets('單日頁匯出：預覽、切換欄位、分享與記住選項', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final vault = Directory.systemTemp.createTempSync('vault_trip_export');
    addTearDown(() => vault.delete(recursive: true));
    File('${vault.path}/trip.md').writeAsStringSync(_trip);
    final note =
        SchemaParser(builtInSchema).parse(filePath: 'trip.md', content: _trip)
            as ItineraryNote;
    final sharer = _FakeSharer();
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
          noteSharerProvider.overrideWithValue(sharer),
          fileSaverProvider.overrideWithValue(
            (name, bytes, {mimeType = ''}) async =>
                saved.add((name, mimeType, bytes.length)),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: DayScreen(note: note, section: '📋 行程概要', index: 0),
        ),
      ),
    );
    await settle();

    await tester.tap(find.byKey(const Key('day-export')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('匯出這一天'));
    await settle();
    String preview() => tester
        .widget<SelectableText>(find.byKey(const Key('export-preview')))
        .data!;

    expect(preview(), contains('・08:00 早餐 好吃'));
    expect(preview(), contains('菜單 https://example.com/menu'));
    expect(preview(), isNot(contains('花費')));

    await tester.tap(find.byKey(const Key('export-times')));
    await settle();
    expect(preview(), contains('・早餐 好吃'));
    await tester.tap(find.byKey(const Key('export-expenses')));
    await settle();
    expect(preview(), contains('花費：1200 午餐'));

    await tester.tap(find.byKey(const Key('export-share')));
    await settle();
    expect(sharer.texts, hasLength(1));
    expect(sharer.texts.single, preview());

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('export-pdf')));
      for (var i = 0; i < 100 && sharer.pdfs.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(sharer.pdfs, hasLength(1));
    expect(String.fromCharCodes(sharer.pdfs.single.take(5)), '%PDF-');

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('export-pdf-download')));
      for (var i = 0; i < 100 && saved.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(saved, hasLength(1));
    expect(saved.single.$1, endsWith('.pdf'));
    expect(saved.single.$2, 'application/pdf');
    expect(saved.single.$3, sharer.pdfs.single.length);

    await tester.tap(find.byKey(const Key('export-reset')));
    await settle();
    expect(preview(), contains('08:00'));
    expect(preview(), isNot(contains('花費')));
  });

  testWidgets('整份行程匯出：標題加每一天，依日期排列', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const trip =
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/19（日）\n- 14:00 咖啡\n\n'
        '### 📆 2025/10/18（六）\n- 08:00 早餐\n';
    final vault = Directory.systemTemp.createTempSync('vault_trip_export_trip');
    addTearDown(() => vault.delete(recursive: true));
    File('${vault.path}/trip.md').writeAsStringSync(trip);
    final note =
        SchemaParser(builtInSchema).parse(filePath: 'trip.md', content: trip)
            as ItineraryNote;
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
          noteSharerProvider.overrideWithValue(_FakeSharer()),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: ExportDayScreen(note: note, section: '', index: null),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('匯出整份行程'), findsOneWidget);
    final text = tester
        .widget<SelectableText>(find.byKey(const Key('export-preview')))
        .data!;
    expect(text.split('\n').first, note.title);
    expect(text.indexOf('2025/10/18'), lessThan(text.indexOf('2025/10/19')));
    expect(text, contains('・08:00 早餐'));
    expect(text, contains('・14:00 咖啡'));

    // 選日期：只留 10/18
    expect(find.text('選擇日期（2 / 2 天）'), findsOneWidget);
    await tester.tap(find.byKey(const Key('export-days')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-day-trip.md|📋 行程概要|0')));
    await tester.pumpAndSettle();
    expect(find.text('選擇日期（1 / 2 天）'), findsOneWidget);
    String preview() => tester
        .widget<SelectableText>(find.byKey(const Key('export-preview')))
        .data!;
    expect(preview(), contains('2025/10/18'));
    expect(preview(), isNot(contains('2025/10/19')));

    // 全不選：提示，不能分享；全選回來
    await tester.tap(find.byKey(const Key('export-days-none')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('export-none')), findsOneWidget);
    expect(find.byKey(const Key('export-share')), findsNothing);
    await tester.tap(find.byKey(const Key('export-days-all')));
    await tester.pumpAndSettle();
    expect(preview(), contains('2025/10/19'));
  });

  testWidgets('一天一個檔案：跨檔案選天，預設只勾進來的那份', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    String day(String date, String what) =>
        '# 行程 $date\n\n## 📋 行程概要\n\n### 📆 $date（六）\n- 09:00 $what\n';
    final files = {
      'a.md': day('2025/10/18', '早餐'),
      'b.md': day('2025/10/19', '咖啡'),
      'c.md': day('2025/10/20', '午餐'),
    };
    final vault = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('vault_trip_export_multi'),
    ))!;
    addTearDown(() => vault.delete(recursive: true));
    files.forEach(
      (name, text) => File('${vault.path}/$name').writeAsStringSync(text),
    );
    final parser = SchemaParser(builtInSchema);
    ItineraryNote note(String name) =>
        parser.parse(filePath: name, content: files[name]!) as ItineraryNote;
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
          noteSharerProvider.overrideWithValue(_FakeSharer()),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: ExportDayScreen(note: note('a.md'), section: '', index: null),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await settle();
    String preview() => tester
        .widget<SelectableText>(find.byKey(const Key('export-preview')))
        .data!;
    // 預設只有 a.md 的那一天，標題是該筆記
    expect(find.text('選擇日期（1 / 3 天）'), findsOneWidget);
    expect(preview().split('\n').first, '行程 2025/10/18');
    expect(preview(), contains('早餐'));
    expect(preview(), isNot(contains('咖啡')));

    // 全選：三天依日期排列，標題用日期範圍
    await tester.tap(find.byKey(const Key('export-days')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-days-all')));
    await tester.pumpAndSettle();
    expect(preview().split('\n').first, '行程 2025/10/18–2025/10/20');
    expect(preview().indexOf('早餐'), lessThan(preview().indexOf('咖啡')));
    expect(preview().indexOf('咖啡'), lessThan(preview().indexOf('午餐')));
    // 每天標出來自哪份筆記
    expect(find.text('行程 2025/10/19'), findsOneWidget);

    // 勾掉 b.md 的那天，再按「只這份行程」回到預設
    await tester.tap(find.byKey(const Key('export-day-b.md|📋 行程概要|0')));
    await tester.pumpAndSettle();
    expect(preview(), isNot(contains('咖啡')));
    expect(preview(), contains('午餐'));
    await tester.tap(find.byKey(const Key('export-days-this-note')));
    await tester.pumpAndSettle();
    expect(preview(), contains('早餐'));
    expect(preview(), isNot(contains('午餐')));
  });
}

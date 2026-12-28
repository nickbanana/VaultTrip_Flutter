import 'package:vault_trip/l10n/app_localizations.dart';
import '../support/l10n.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/app_update_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/share_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/services/update/app_update_backend.dart';
import 'package:vault_trip/views/home/home_screen.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';
import 'package:vault_trip/views/share/share_import_screen.dart';
import 'package:vault_trip/views/vault_browser/vault_browser_screen.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/widgets/settings/folder_onboarding.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';

import '../support/fakes.dart';
import '../support/sync_vault.dart';
import 'screen_harness.dart';

class _DownloadedUpdate implements AppUpdateBackend {
  @override
  bool get supported => true;
  @override
  Future<PlayUpdateStatus> check() async => PlayUpdateStatus.downloaded;
  @override
  Future<StartUpdateResult> startFlexible() async => StartUpdateResult.started;
  @override
  Future<void> complete() async {}
}

void main() {
  const trip = '# 行程\n\n## 📋 行程概要\n\n### 📆 2099/10/18（日）\n- 早餐\n';
  const places = '# 景點\n\n## 🍜 美食推薦\n\n### 甲\n- 備註：\n';
  late Vault vault;
  setUp(() => vault = Vault.create());

  group('載入筆記', () {
    ProviderContainer open() {
      final c = ProviderContainer.test(
        overrides: vault.overrides,
        retry: (_, _) => null,
      );
      c.listen(parsedNotesProvider, (_, _) {}, onError: (_, _) {});
      return c;
    }

    test('一份讀不出來的筆記不影響其他筆記，並記下是哪一份', () async {
      vault.write('a.md', trip);
      vault.file('big5.md').writeAsBytesSync([0xA4, 0xA4, 0xA4, 0xE5]);
      final state = await open().read(parsedNotesProvider.future);
      expect(state.notes.map((n) => n.filePath), ['a.md']);
      expect(state.unreadable, ['big5.md']);
    });

    test('每一份都讀不出來時仍然是錯誤', () async {
      vault.file('big5.md').writeAsBytesSync([0xA4, 0xA4, 0xA4, 0xE5]);
      await expectLater(
        open().read(parsedNotesProvider.future),
        throwsA(isA<VaultStorageException>()),
      );
    });

    test('重新整理會重讀在 App 外改過的 schema.yml', () async {
      vault.write('schema.yml', builtInSchemaSource);
      vault.write('a.md', trip);
      final c = open();
      await c.read(parsedNotesProvider.future);
      vault.write(
        'schema.yml',
        builtInSchemaSource.replaceAll('📋 行程概要', '📋 每日'),
      );
      vault.write('a.md', trip.replaceAll('📋 行程概要', '📋 每日'));
      await c.read(parsedNotesProvider.notifier).updateNotes();
      final note =
          c.read(parsedNotesProvider).value!.notes.single as ItineraryNote;
      expect(note.data['📋 每日'], isA<List<dynamic>>());
    });
  });

  testWidgets('首頁說明哪些筆記讀不出來', (tester) async {
    vault.write('a.md', trip);
    vault.file('big5.md').writeAsBytesSync([0xA4, 0xA4, 0xA4, 0xE5]);
    await vault.pump(tester, HomeScreen(clock: () => DateTime(2099, 10, 18)));
    expect(find.textContaining('big5.md'), findsOneWidget);
  });

  group('筆記瀏覽', () {
    testWidgets('重新打開時列出新加的檔案', (tester) async {
      vault.write('a.md', 'x');
      await vault.pump(
        tester,
        launcher(
          (context, _) => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const VaultBrowserScreen()),
          ),
        ),
      );
      await tester.tap(find.text('go'));
      await settle(tester);
      expect(find.text('a.md'), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      vault.write('new.md', 'x');
      await tester.tap(find.text('go'));
      await settle(tester);
      expect(find.text('new.md'), findsOneWidget);
    });

    testWidgets('讀不到資料夾時說明原因，不是空白', (tester) async {
      vault.storage.failList = true;
      await vault.pump(tester, const VaultBrowserScreen());
      expect(find.textContaining('測試用的失敗'), findsOneWidget);
    });
  });

  group('schema 編輯', () {
    Future<void> rename(WidgetTester tester, String to) async {
      final tile = find.byKey(const Key('schema-place-list-section-3'));
      await tester.scrollUntilVisible(
        tile,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name-input')), to);
      await tester.pump();
      await tester.tap(find.byKey(const Key('name-save')));
      await settle(tester, 10);
    }

    List<String> headings() => [
      for (final s
          in SchemaLoader().parse(vault.read('schema.yml')).placeList.sections)
        s.heading,
    ];

    testWidgets('schema.yml 在 App 外多了一個區塊：不會改到別的區塊', (tester) async {
      vault.write('schema.yml', builtInSchemaSource);
      vault.write('景點.md', places);
      await vault.pump(tester, const SchemaEditorScreen());
      final changed = builtInSchemaSource.replaceFirst(
        '  place_list:\n    sections:\n',
        '  place_list:\n    sections:\n'
            '      - heading: "新區塊X"\n        items: place_item\n',
      );
      expect(changed, isNot(builtInSchemaSource));
      vault.write('schema.yml', changed);
      final before = headings();
      await rename(tester, '🍣 美食');
      expect(headings(), before);
      expect(find.textContaining('schema.yml 已經被其他程式改過'), findsOneWidget);
      // 畫面換成最新的內容，可以直接再改一次
      await tester.pumpAndSettle();
      expect(find.text('新區塊X'), findsOneWidget);
    });

    testWidgets('改名後有一份筆記讀不出來：其他的照樣可以遷移', (tester) async {
      vault.write('schema.yml', builtInSchemaSource);
      vault.write('景點.md', places);
      vault.write('other.md', '# x\n');
      await vault.pump(tester, const SchemaEditorScreen());
      vault.storage.failRead = 'other.md';
      await rename(tester, '🍣 美食');
      expect(find.text('讓既有筆記跟上新的 schema？'), findsOneWidget);
      expect(find.textContaining('other.md'), findsOneWidget);
    });
  });

  testWidgets('分享匯入：建立新清單時讀不到資料夾會說明', (tester) async {
    vault.write('景點.md', places);
    await vault.pump(
      tester,
      const ShareImportScreen(sharedText: '店\nhttps://maps.app.goo.gl/abc'),
      extra: [
        redirectFetcherProvider.overrideWithValue(
          (_) async =>
              'https://www.google.com/maps/place/New/data=!3d35.7001!4d139.7',
        ),
      ],
    );
    vault.storage.failIsDirectory = true;
    await tester.tap(find.text('建立新清單'));
    await settle(tester);
    expect(find.textContaining('無法建立清單'), findsOneWidget);
  });

  for (final (name, hasNote) in [('空資料夾', false), ('沒有 schema.yml', true)]) {
    testWidgets('首次引導（$name）寫入失敗會說明', (tester) async {
      if (hasNote) vault.write('a.md', '# a');
      vault.storage.failWrite = true;
      await vault.pump(tester, launcher(pickFolderWithOnboarding));
      await tester.tap(find.text('go'));
      await settle(tester);
      await tester.tap(
        hasNote
            ? find.byType(FilledButton)
            : find.byKey(const Key('new-trip-sample')),
      );
      await settle(tester);
      expect(find.textContaining('無法建立檔案'), findsOneWidget);
    });
  }

  testWidgets('更新已下載：多次回到 App 也只有一個提示', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdateBackendProvider.overrideWithValue(_DownloadedUpdate()),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: testLocale,

          home: UpdateCheck(child: Scaffold(body: Text('home'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.drag(find.byType(SnackBar), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('沒有地圖 App 時改開網頁版，都打不開才回報失敗', (tester) async {
    final calls = <String>[];
    var webWorks = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        // Android 11+ 沒宣告 queries：canLaunch 一律說不行，但 launch 可能成功
        if (call.method == 'canLaunch') return false;
        final url = (call.arguments as Map)['url'] as String;
        calls.add(url.split(':').first);
        return url.startsWith('https') && webWorks;
      },
    );
    expect(await openInMapsApp(latitude: 35, longitude: 139), isTrue);
    expect(calls, ['geo', 'https']);
    webWorks = false;
    expect(await openInMapsApp(latitude: 35, longitude: 139), isFalse);
  });
}

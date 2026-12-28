import '../support/l10n.dart';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';

import '../support/fakes.dart';
import '../support/sync_vault.dart';

const _trip = '行程-東京春遊.md';

/// 指定的路徑寫入失敗；記錄寫了幾次
class _FlakyStorage extends SyncVaultStorage {
  final Set<String> failing;
  final List<String> writes;
  const _FlakyStorage(super.rootPath, this.failing, this.writes);

  @override
  Future<void> writeString(String path, String content) async {
    if (failing.contains(path)) throw VaultStorageException(path, '寫不進去');
    writes.add(path);
    await super.writeString(path, content);
  }
}

String _fixture(String name) =>
    File('test/fixtures/ai_replies/$name.md').readAsStringSync();

void main() {
  late Directory vault;
  late Set<String> failing;
  late List<String> writes;

  File file(String path) => File('${vault.path}/$path');

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    failing = {};
    writes = [];
    vault = await Directory.systemTemp.createTemp('vault_trip_ai_apply');
    addTearDown(() => vault.delete(recursive: true));
    for (final f in Directory('docs/sample-trip').listSync(recursive: true)) {
      if (f is! File) continue;
      final rel = f.path.replaceAll('\\', '/').split('docs/sample-trip/').last;
      file(rel)
        ..createSync(recursive: true)
        ..writeAsBytesSync(f.readAsBytesSync());
    }
  });

  Future<void> open(
    WidgetTester tester,
    String reply, {
    bool hasVault = true,
  }) async {
    tester.view.physicalSize = const Size(1000, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            () => FakeSettings(hasVault ? vault.path : null),
          ),
          vaultStorageProvider.overrideWith(
            (ref) async => hasVault
                ? _FlakyStorage(vault.path, failing, writes)
                : const NoVaultStorage(),
          ),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    Navigator.of(context).push(AiApplyScreen.route(reply)),
                child: const Text('開啟'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('開啟'));
    await settle(tester, 10);
  }

  Checkbox checkbox(WidgetTester tester, int index) =>
      tester.widget<Checkbox>(find.byKey(Key('ai-change-$index')));

  final apply = find.byKey(const Key('ai-apply'));

  testWidgets('兩段都勾選；按了才寫，寫完回到前一頁', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    final original = file(_trip).readAsStringSync();
    expect(find.text('3/12（五）'), findsOneWidget);
    expect(find.text('✅ 待辦事項'), findsOneWidget);
    expect(find.textContaining('行程-東京春遊　+1 −1'), findsNWidgets(2));
    expect(checkbox(tester, 0).value, isTrue);
    expect(checkbox(tester, 1).value, isTrue);
    expect(find.text('套用 2 段'), findsOneWidget);
    expect(file(_trip).readAsStringSync(), original);

    await tester.tap(apply);
    await tester.tap(apply, warnIfMissed: false);
    await settle(tester, 20);
    expect(find.byType(AiApplyScreen), findsNothing);
    expect(find.text('已套用 2 段'), findsOneWidget);
    expect(writes.where((p) => p == _trip), hasLength(1));
    final updated = file(_trip).readAsStringSync();
    expect(updated, contains('- 16:00-18:00 [[景點-東京#淺草寺]]'));
    expect(updated, contains('⏰ 2027-03-12 15:00'));
    final backups = Directory('${vault.path}/.vault_trip/backups').listSync();
    expect(File('${backups.single.path}/$_trip').readAsStringSync(), original);
  });

  testWidgets('差異有加減符號，沒改的長段落收合、點了展開', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    expect(find.text('− - 15:30-17:30 [[景點-東京#淺草寺]]'), findsOneWidget);
    expect(find.text('+ - 16:00-18:00 [[景點-東京#淺草寺]]'), findsOneWidget);
    expect(find.textContaining('抽籤'), findsNothing);
    final folded = find.textContaining('行沒有變動');
    expect(folded, findsWidgets);
    await tester.tap(find.byKey(const Key('ai-fold-0-1')));
    await settle(tester);
    expect(find.textContaining('抽籤'), findsOneWidget);
  });

  testWidgets('取消勾選其中一段：只寫另一段，並說明提醒還沒改', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    expect(find.textContaining('的提醒還是'), findsNothing);
    await tester.tap(find.byKey(const Key('ai-change-1')));
    await settle(tester);
    expect(find.textContaining('的提醒還是 3/12 14:30'), findsOneWidget);
    expect(find.text('套用 1 段'), findsOneWidget);
    await tester.tap(apply);
    await settle(tester, 20);
    final updated = file(_trip).readAsStringSync();
    expect(updated, contains('- 16:00-18:00'));
    expect(updated, contains('⏰ 2027-03-12 14:30'));
  });

  testWidgets('垃圾桶把一段從清單移除，可以復原；不動筆記', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    final original = file(_trip).readAsStringSync();
    // 移除前改過的勾選，移除別段之後還是跟著原本那段
    await tester.tap(find.byKey(const Key('ai-change-1')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('ai-remove-0')));
    await settle(tester);
    expect(find.text('3/12（五）'), findsNothing);
    expect(checkbox(tester, 1).value, isFalse);
    expect(file(_trip).readAsStringSync(), original);

    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(find.text('3/12（五）'), findsOneWidget);
    expect(find.text('套用 1 段'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-remove-1')));
    await settle(tester);
    await tester.tap(apply);
    await settle(tester, 20);
    final updated = file(_trip).readAsStringSync();
    expect(updated, contains('- 16:00-18:00'));
    expect(updated, contains('⏰ 2027-03-12 14:30'));
  });

  testWidgets('全部移除：說明沒有要套用的，仍可復原', (tester) async {
    await open(tester, _fixture('住宿取消期限'));
    await tester.tap(find.byKey(const Key('ai-remove-0')));
    await settle(tester);
    expect(find.textContaining('都移除了'), findsOneWidget);
    expect(apply, findsNothing);
    await tester.tap(find.text('復原'));
    await settle(tester);
    expect(find.text('套用 1 段'), findsOneWidget);
  });

  testWidgets('同一段重複出現：移除一個，另一個就能套用', (tester) async {
    final reply = _fixture('住宿取消期限');
    await open(
      tester,
      '$reply\n${reply.replaceAll('2027-03-09', '2027-03-08')}',
    );
    expect(find.textContaining('重複'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);
    await tester.tap(find.byKey(const Key('ai-remove-0')));
    await settle(tester);
    expect(find.textContaining('重複'), findsNothing);
    await tester.tap(apply);
    await settle(tester, 20);
    expect(
      file(_trip).readAsStringSync(),
      contains('取消期限：2027-03-08 23:59 JST'),
    );
  });

  testWidgets('移除後重新進來還是移除的；重開 app 也是，可以全部復原', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    await tester.tap(find.byKey(const Key('ai-remove-0')));
    await settle(tester);
    expect(find.text('已移除 1 段'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.text('開啟'));
    await settle(tester, 10);
    expect(find.text('3/12（五）'), findsNothing);
    expect(find.text('套用 1 段'), findsOneWidget);

    // 重開 app：狀態全部重建，只剩存在手機上的設定
    await tester.pumpWidget(const SizedBox());
    await open(tester, _fixture('淺草寺延後'));
    expect(find.text('3/12（五）'), findsNothing);
    await tester.tap(find.text('全部復原'));
    await settle(tester);
    expect(find.text('3/12（五）'), findsOneWidget);
    expect(find.textContaining('已移除'), findsNothing);

    // 復原也要記住
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.text('開啟'));
    await settle(tester, 10);
    expect(find.text('3/12（五）'), findsOneWidget);
  });

  testWidgets('已移除清單展開後可以只復原其中一段，重新進來也是', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    for (final i in [0, 1]) {
      await tester.tap(find.byKey(Key('ai-remove-$i')));
      await settle(tester);
    }
    // 全部移除時也能展開
    expect(find.textContaining('都移除了'), findsOneWidget);
    expect(find.byKey(const Key('ai-removed-0')), findsNothing);
    await tester.tap(find.byKey(const Key('ai-removed-toggle')));
    await settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('ai-removed-0')),
        matching: find.text('3/12（五）'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('ai-restore-1')));
    await settle(tester);
    expect(find.text('已移除 1 段'), findsOneWidget);
    expect(find.byKey(const Key('ai-change-1')), findsOneWidget);
    expect(find.byKey(const Key('ai-change-0')), findsNothing);
    // 還是展開的，可以接著復原下一段
    expect(find.byKey(const Key('ai-removed-0')), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.text('開啟'));
    await settle(tester, 10);
    expect(find.text('套用 1 段'), findsOneWidget);
    expect(find.text('已移除 1 段'), findsOneWidget);
  });

  testWidgets('AI 重新改過的同一段是新的內容，照樣列出來', (tester) async {
    await open(tester, _fixture('住宿取消期限'));
    await tester.tap(find.byKey(const Key('ai-remove-0')));
    await settle(tester);
    await tester.pumpWidget(const SizedBox());
    await open(
      tester,
      _fixture('住宿取消期限').replaceAll('2027-03-09', '2027-03-08'),
    );
    expect(find.text('套用 1 段'), findsOneWidget);
  });

  testWidgets('一模一樣的兩段只移除按的那一個，重新進來也是', (tester) async {
    final reply = _fixture('住宿取消期限');
    await open(tester, '$reply\n$reply');
    await tester.tap(find.byKey(const Key('ai-remove-1')));
    await settle(tester);
    expect(find.text('套用 1 段'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.text('開啟'));
    await settle(tester, 10);
    expect(find.text('套用 1 段'), findsOneWidget);
    expect(find.text('已移除 1 段'), findsOneWidget);
  });

  testWidgets('代碼不出現在畫面上，寫進檔案的是原值', (tester) async {
    await open(tester, _fixture('住宿取消期限'));
    expect(find.textContaining('DEMO-12345'), findsNothing);
    await tester.tap(apply);
    await settle(tester, 20);
    final updated = file(_trip).readAsStringSync();
    expect(updated, contains('訂房代碼：DEMO-12345'));
    expect(updated, contains('取消期限：2027-03-09 23:59 JST'));
  });

  testWidgets('不能套用、沒有變動的不能勾；都沒得套用時按鈕停用', (tester) async {
    final original = file(
      '行程-0316加碼一天.md',
    ).readAsStringSync().replaceAll('\r\n', '\n');
    final day = original.substring(original.indexOf('### ')).trimRight();
    await open(
      tester,
      '@@蕉遊 day/2027-03-16 new\n${day.split('\n## ').first.trimRight()}\n@@蕉遊 end\n'
      '@@蕉遊 day/2027-05-01 v=00000000\n- 甲\n@@蕉遊 end',
    );
    expect(checkbox(tester, 0).onChanged, isNull);
    expect(checkbox(tester, 1).onChanged, isNull);
    expect(find.text('沒有變動'), findsOneWidget);
    expect(find.textContaining('還沒有這天'), findsOneWidget);
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);
  });

  testWidgets('有警告的預設不勾，可以自己勾；顯示網域', (tester) async {
    await open(
      tester,
      _fixture('淺草寺延後').replaceFirst('雷門拍照', '[看](https://evil.example/x)'),
    );
    expect(checkbox(tester, 0).value, isFalse);
    expect(find.textContaining('evil.example'), findsWidgets);
    expect(find.byType(Image), findsNothing);
    await tester.tap(find.byKey(const Key('ai-change-0')));
    await settle(tester);
    expect(checkbox(tester, 0).value, isTrue);
    expect(find.text('套用 2 段'), findsOneWidget);
  });

  const newDay =
      '@@蕉遊 day/2027-03-20 new\n### 📆 2027/03/20（六）\n\n- 10:00 甲\n@@蕉遊 end';

  testWidgets('全選：有警告的也勾並提醒，不能套用的不勾；再按一次全部取消', (tester) async {
    String place(String list, String name) =>
        '@@蕉遊 place/$list#$name new\n### $name\n- 備註：甲\n@@蕉遊 end';
    await open(
      tester,
      [
        place('景點-東京', '藏前咖啡'),
        place('景點-橫濱', '紅磚倉庫'),
        place('景點-東京', '淺草寺'),
      ].join('\n'),
    );
    final all = find.byKey(const Key('ai-select-all'));
    bool? value() => tester
        .widget<Checkbox>(
          find.descendant(of: all, matching: find.byType(Checkbox)),
        )
        .value;
    List<bool?> each() => [
      for (var i = 0; i < 3; i++) checkbox(tester, i).value,
    ];
    final warned = find.byKey(const Key('ai-selected-warned'));

    expect(each(), [true, false, false]);
    expect(value(), isNull, reason: '只勾了一部分');
    expect(warned, findsNothing);

    await tester.tap(find.text('全選'));
    await settle(tester);
    expect(each(), [true, true, false]);
    expect(value(), isTrue);
    expect(find.text('套用 2 段'), findsOneWidget);
    expect(warned, findsOneWidget);

    await tester.tap(find.descendant(of: all, matching: find.byType(Checkbox)));
    await settle(tester);
    expect(each(), [false, false, false]);
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);

    await tester.tap(find.text('全選'));
    await settle(tester);
    await tester.tap(apply);
    await settle(tester, 20);
    expect(file('景點-東京.md').readAsStringSync(), contains('### 藏前咖啡'));
    expect(file('景點-橫濱.md').readAsStringSync(), contains('### 紅磚倉庫'));
  });

  testWidgets('只有一段：不顯示全選', (tester) async {
    await open(tester, newDay);
    expect(find.byKey(const Key('ai-select-all')), findsNothing);
  });

  testWidgets('新的一天可以建立新筆記並改檔名', (tester) async {
    await open(tester, newDay);
    await tester.tap(find.byKey(const Key('ai-place-0')));
    await settle(tester);
    await tester.tap(find.text('建立新筆記').last);
    await settle(tester);
    final name = find.byKey(const Key('ai-file-0'));
    expect(tester.widget<TextField>(name).controller!.text, '行程-0320');
    await tester.enterText(name, '第五天');
    await settle(tester);
    await tester.tap(apply);
    await settle(tester, 20);
    expect(file('第五天.md').readAsStringSync(), contains('- 10:00 甲'));
    expect(file('行程-0320.md').existsSync(), isFalse);
  });

  testWidgets('新景點可以選類別', (tester) async {
    await open(
      tester,
      '@@蕉遊 place/景點-東京#藏前咖啡 new\n### 藏前咖啡\n- 備註：安靜\n@@蕉遊 end',
    );
    await tester.tap(find.byKey(const Key('ai-place-0')));
    await settle(tester);
    await tester.tap(find.text('🍜 美食推薦').last);
    await settle(tester);
    await tester.tap(apply);
    await settle(tester, 20);
    final text = file('景點-東京.md').readAsStringSync();
    expect(text.indexOf('### 藏前咖啡'), greaterThan(text.indexOf('## 🍜 美食推薦')));
  });

  testWidgets('新景點的清單還不存在：可以改放進既有的，或建立新的', (tester) async {
    await open(
      tester,
      '@@蕉遊 place/景點-橫濱#紅磚倉庫 new\n### 紅磚倉庫\n- 備註：安靜\n@@蕉遊 end',
    );
    expect(checkbox(tester, 0).value, isFalse);
    await tester.tap(find.byKey(const Key('ai-list-0')));
    await settle(tester);
    await tester.tap(find.text('景點-東京').last);
    await settle(tester);
    expect(find.textContaining('會建立新的'), findsNothing);
    await tester.tap(find.byKey(const Key('ai-list-0')));
    await settle(tester);
    await tester.tap(find.text('建立新清單：景點-橫濱').last);
    await settle(tester);
    if (checkbox(tester, 0).value != true) {
      await tester.tap(find.byType(Checkbox).first);
      await settle(tester);
    }
    await tester.tap(apply);
    await settle(tester, 20);
    expect(file('景點-橫濱.md').readAsStringSync(), contains('### 紅磚倉庫'));
  });

  testWidgets('看的時候檔案被改：什麼都不寫，差異換成新的', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    final changed = file(_trip).readAsStringSync().replaceFirst('雷門拍照', '電腦改的');
    file(_trip).writeAsStringSync(changed);
    await tester.tap(apply);
    await settle(tester, 30);
    expect(find.byType(AiApplyScreen), findsOneWidget);
    expect(find.textContaining('筆記剛被修改'), findsOneWidget);
    expect(file(_trip).readAsStringSync(), changed);
    expect(writes, isEmpty);
    expect(checkbox(tester, 0).value, isFalse);
    expect(find.text('−   - 電腦改的'), findsOneWidget);
  });

  testWidgets('CRLF 的待選行程與代購清單也能套用', (tester) async {
    String crlf(String path) {
      final text = file(
        path,
      ).readAsStringSync().replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');
      file(path).writeAsStringSync(text);
      return text.replaceAll('\r\n', '\n');
    }

    final wish = crlf('待選行程/谷根千散步.md').trim();
    final list = crlf('代購清單.md');
    final body = list.substring(list.indexOf('## ')).trimRight();
    await open(
      tester,
      '@@蕉遊 wish/谷根千散步 v=00000000\n${wish.replaceFirst('根津神社', '根津神社早上')}\n@@蕉遊 end\n'
      '@@蕉遊 section/代購清單#🛍️ 購物/代購事項 v=00000000\n'
      '${body.replaceFirst('數量：2', '數量：9')}\n@@蕉遊 end',
    );
    for (final i in [0, 1]) {
      await tester.tap(find.byKey(Key('ai-change-$i')));
      await settle(tester);
    }
    await tester.tap(apply);
    await settle(tester, 30);
    expect(find.byType(AiApplyScreen), findsNothing);
    final saved = file('待選行程/谷根千散步.md').readAsStringSync();
    expect(saved, contains('根津神社早上'));
    expect(RegExp(r'(?<!\r)\n').hasMatch(saved), isFalse);
    expect(file('代購清單.md').readAsStringSync(), contains('數量：9'));
  });

  testWidgets('勾選之後多出新的警告：取消勾選', (tester) async {
    await open(tester, _fixture('淺草寺延後'));
    // 自己取消再勾回來，算是使用者選過
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('ai-change-0')));
      await settle(tester);
    }
    expect(checkbox(tester, 0).value, isTrue);
    file(_trip).writeAsStringSync(
      file(_trip).readAsStringSync().replaceFirst('雷門拍照', '電腦改的'),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AiApplyScreen)),
    );
    await container.read(parsedNotesProvider.notifier).updateNotes();
    await settle(tester, 20);
    expect(find.textContaining('你改過'), findsOneWidget);
    expect(checkbox(tester, 0).value, isFalse);
  });

  testWidgets('寫到一半失敗：說明狀況，可以重試', (tester) async {
    failing.add('代購清單.md');
    final list = file('代購清單.md').readAsStringSync().replaceAll('\r\n', '\n');
    final body = list.substring(list.indexOf('## ')).trimRight();
    await open(
      tester,
      '${_fixture('淺草寺延後')}\n'
      '@@蕉遊 section/代購清單#🛍️ 購物/代購事項 v=00000000\n'
      '${body.replaceFirst('數量：2', '數量：9')}\n@@蕉遊 end',
    );
    await tester.tap(find.byKey(const Key('ai-change-2')));
    await settle(tester);
    await tester.tap(apply);
    await settle(tester, 30);
    expect(find.byType(AiApplyScreen), findsOneWidget);
    final message = find.byKey(const Key('ai-apply-error'));
    expect(message, findsOneWidget);
    final text = tester.widget<Text>(message).data!;
    expect(text, contains('已寫入：行程-東京春遊'));
    expect(text, contains('還沒寫入：代購清單'));
    expect(text, contains('.vault_trip/backups/'));
    expect(find.text('沒有變動'), findsNWidgets(2));
    expect(find.text('套用 1 段'), findsOneWidget);

    failing.clear();
    await tester.tap(apply);
    await settle(tester, 30);
    expect(find.byType(AiApplyScreen), findsNothing);
    expect(file('代購清單.md').readAsStringSync(), contains('數量：9'));
  });

  testWidgets('沒有段落、空的、沒選資料夾', (tester) async {
    await open(tester, '好的，我幫你改');
    expect(find.textContaining('找不到 AI 的修改'), findsOneWidget);
    expect(apply, findsNothing);
  });

  testWidgets('剪貼簿是空的', (tester) async {
    await open(tester, '  ');
    expect(find.textContaining('剪貼簿是空的'), findsOneWidget);
  });

  testWidgets('沒選資料夾', (tester) async {
    await open(tester, _fixture('淺草寺延後'), hasVault: false);
    expect(find.text('請先選擇旅途資料夾'), findsOneWidget);
  });

  testWidgets('從剪貼簿開啟', (tester) async {
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': _fixture('住宿取消期限')}
          : null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await open(tester, '');
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    AiApplyScreen.openFromClipboard(tester.element(find.text('開啟')));
    await settle(tester, 10);
    expect(find.text('🛏️ 住宿'), findsOneWidget);
  });
}

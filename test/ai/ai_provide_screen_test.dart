import '../support/l10n.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/file_saver_provider.dart';
import 'package:vault_trip/services/ai/ai_agent.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/share/note_sharer.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';

import '../support/fakes.dart';
import '../support/sync_vault.dart';

class _FakeSharer implements NoteSharer {
  final texts = <String>[];
  final files = <(String, String)>[];

  /// 使用者有沒有選對象
  var picks = true;

  /// 有值就等到完成才回傳（回到 app 才收到結果）
  Completer<void>? hold;

  @override
  Future<bool> shareText(String markdown, {required String title}) async {
    texts.add(markdown);
    return picks;
  }

  @override
  Future<bool> shareFile(String markdown, {required String fileName}) async =>
      fail('text/markdown 在 Gemini 收不到');

  @override
  Future<bool> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async {
    expect(mimeType, 'text/plain');
    files.add((fileName, utf8.decode(bytes)));
    await hold?.future;
    return picks;
  }
}

/// [extra] 的檔案在原文前面接一段很長的內容
class _ExtraStorage extends SyncVaultStorage {
  final Map<String, String> extra;
  const _ExtraStorage(super.rootPath, this.extra);

  @override
  Future<String> readString(String path) async {
    final head = extra[path];
    return head == null
        ? super.readString(path)
        : '$head${'- 很長的說明文字\n' * 1500}';
  }
}

/// 讀檔卡住，直到 [gate] 完成；[error] 有值就改丟錯誤
class _SlowStorage extends SyncVaultStorage {
  final Completer<void> gate;
  final Object? error;
  const _SlowStorage(super.rootPath, this.gate, {this.error});

  @override
  Future<String> readString(String path) async {
    await gate.future;
    if (error != null) throw error!;
    return super.readString(path);
  }
}

/// 每次讀檔與列檔都等目前的 [gate]
// ignore: must_be_immutable
class _ReloadStorage extends SyncVaultStorage {
  Completer<void> gate;
  _ReloadStorage(super.rootPath, this.gate);

  @override
  Future<String> readString(String path) async {
    await gate.future;
    return super.readString(path);
  }
}

class _FixedAgent extends AiAgentNotifier {
  final AiAgent agent;
  _FixedAgent(this.agent);
  @override
  Future<AiAgent> build() async => agent;
}

void main() {
  late _FakeSharer sharer;
  late List<String> copied;
  late List<(String, String)> saved;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    sharer = _FakeSharer();
    copied = [];
    saved = [];
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String fragment, {
    String? vault = 'docs/sample-trip',
    VaultStorage? storage,
    AiAgent? agent,
  }) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (storage == null)
            syncVaultOverride
          else
            vaultStorageProvider.overrideWith((ref) async => storage),
          settingsProvider.overrideWith(() => FakeSettings(vault)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
          noteSharerProvider.overrideWithValue(sharer),
          fileSaverProvider.overrideWithValue(
            (name, bytes, {mimeType = ''}) async =>
                saved.add((name, utf8.decode(bytes))),
          ),
          if (agent != null)
            aiAgentProvider.overrideWith(() => _FixedAgent(agent)),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: AiProvideScreen(
            link: parseAiLink(Uri.parse('$aiLinkBase#$fragment'))!,
          ),
        ),
      ),
    );
    await settle(tester);
    return ProviderScope.containerOf(
      tester.element(find.byType(AiProvideScreen)),
    );
  }

  String preview(WidgetTester tester) =>
      tester.widget<SelectableText>(find.byKey(const Key('ai-preview'))).data!;

  testWidgets('顯示摘要、字數與全文，不會自動送出', (tester) async {
    await open(tester, 'day=2027-03-12&todos');
    expect(find.textContaining('3/12（五）、待辦事項'), findsOneWidget);
    final text = preview(tester);
    expect(text, startsWith(aiReminder()));
    expect(text, contains('搭 CI100 飛東京'));
    expect(text, contains('辦護照'));
    expect(find.textContaining('${text.length} 字'), findsOneWidget);
    expect(copied, isEmpty);
    expect(sharer.texts, isEmpty);
  });

  testWidgets('複製與分享的就是預覽的全文', (tester) async {
    await open(tester, 'day=2027-03-12');
    final text = preview(tester);
    await tester.tap(find.byKey(const Key('ai-copy')));
    await settle(tester);
    expect(copied, [text]);
    expect(find.text('已複製，回到 AI 貼上'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-share')));
    await settle(tester);
    expect(sharer.texts, [text]);
  });

  testWidgets('分享檔案：內容就是預覽的全文，檔名是日期', (tester) async {
    await open(tester, 'day=2027-03-12');
    await tester.tap(find.byKey(const Key('ai-file')));
    await settle(tester);
    expect(sharer.files, [('蕉遊-3-12.md', preview(tester))]);
    expect(sharer.texts, isEmpty);
    expect(find.text('內容較長，建議用「分享檔案」或「下載檔案」'), findsNothing);
  });

  testWidgets('超過一萬字建議分享檔案，複製仍可用', (tester) async {
    await open(
      tester,
      'day=2027-04-01',
      storage: const _ExtraStorage('docs/sample-trip', {
        '行程-東京春遊.md': '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n',
      }),
    );
    expect(preview(tester).length, greaterThan(10000));
    expect(find.text('內容較長，建議用「分享檔案」或「下載檔案」'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-copy')));
    await settle(tester);
    expect(copied, [preview(tester)]);
  });

  testWidgets('窄螢幕、大字體：四個按鈕放得下', (tester) async {
    await open(tester, 'day=2027-03-12');
    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await settle(tester);
    expect(tester.takeException(), isNull);
    for (final key in ['ai-copy', 'ai-share', 'ai-file', 'ai-download']) {
      expect(find.byKey(Key(key)).hitTestable(), findsOneWidget);
    }
  });

  group('用完離開返回路徑', () {
    Future<void> openOnTop(WidgetTester tester) async {
      await open(tester, 'index');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          AiProvideScreen.route(
            parseAiLink(Uri.parse('$aiLinkBase#day=2027-03-12'))!,
          ),
        ),
      );
      await settle(tester);
    }

    /// 切到別的 app 再回來
    Future<void> leaveAndReturn(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
    }

    final screens = find.byType(AiProvideScreen, skipOffstage: false);

    testWidgets('複製後留著，離開 app 才關', (tester) async {
      await openOnTop(tester);
      await tester.tap(find.byKey(const Key('ai-copy')));
      await settle(tester);
      expect(screens, findsNWidgets(2));
      await leaveAndReturn(tester);
      expect(screens, findsOneWidget);
    });

    testWidgets('還沒送出就離開：留著；回來再複製也不會馬上關', (tester) async {
      await openOnTop(tester);
      await leaveAndReturn(tester);
      expect(screens, findsNWidgets(2));
      await tester.tap(find.byKey(const Key('ai-copy')));
      await settle(tester);
      expect(screens, findsNWidgets(2));
    });

    testWidgets('取消分享：留著', (tester) async {
      sharer.picks = false;
      await openOnTop(tester);
      await tester.tap(find.byKey(const Key('ai-share')));
      await settle(tester);
      await leaveAndReturn(tester);
      expect(screens, findsNWidgets(2));
    });

    testWidgets('回到 app 才收到分享結果：一樣關', (tester) async {
      sharer.hold = Completer<void>();
      await openOnTop(tester);
      await tester.tap(find.byKey(const Key('ai-file')));
      await tester.pump();
      await leaveAndReturn(tester);
      expect(screens, findsNWidgets(2));
      sharer.hold!.complete();
      await settle(tester);
      expect(screens, findsOneWidget);
    });
  });

  testWidgets('隱藏開關：顯示幾處，關掉後出現原值；沒有的不顯示', (tester) async {
    await open(tester, 'section=${Uri.encodeComponent('行程-東京春遊#🛏️ 住宿')}');
    expect(find.text('隱藏訂房代碼（1 處）'), findsOneWidget);
    expect(find.textContaining('隱藏委託人'), findsNothing);
    expect(preview(tester), isNot(contains('DEMO-12345')));
    await tester.tap(find.text('隱藏訂房代碼（1 處）'));
    await settle(tester);
    expect(preview(tester), contains('DEMO-12345'));
    expect(find.text('隱藏訂房代碼（1 處）'), findsOneWidget);
  });

  testWidgets('關掉再打開「附上…」：開關位置不變，不會按到隱藏訂房代碼', (tester) async {
    await open(tester, 'day=2027-03-12');
    final info = find.text('附上當天的住宿、航班與交通');
    final at = tester.getCenter(info);
    expect(find.text('隱藏訂房代碼（1 處）'), findsOneWidget);
    await tester.tapAt(at);
    await settle(tester);
    expect(tester.getCenter(info), at);
    final hide = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, '隱藏訂房代碼（0 處）'),
    );
    expect((hide.value, hide.onChanged), (true, null));
    // 同一個位置再按一次：打開的是同一個開關，代碼仍然隱藏
    await tester.tapAt(at);
    await settle(tester);
    expect(tester.getCenter(info), at);
    expect(preview(tester), contains('@@參考 當天的其他資訊'));
    expect(preview(tester), isNot(contains('DEMO-12345')));
  });

  testWidgets('單日可以選擇附不附景點', (tester) async {
    await open(tester, 'day=2027-03-12');
    expect(preview(tester), contains('@@參考 景點'));
    await tester.tap(find.text('附上引用景點的地址與備註'));
    await settle(tester);
    expect(preview(tester), isNot(contains('@@參考 景點')));
    expect(preview(tester), contains('@@參考 當天的其他資訊'));
    await tester.tap(find.text('附上當天的住宿、航班與交通'));
    await settle(tester);
    expect(preview(tester), isNot(contains('@@參考')));
  });

  testWidgets('列出看不懂與找不到的', (tester) async {
    await open(tester, 'day=2027-03-20&foo=1&todos');
    expect(find.textContaining('看不懂：foo=1'), findsOneWidget);
    expect(find.textContaining('找不到：2027-03-20'), findsOneWidget);
  });

  testWidgets('只要規則：沒有開關，複製後記住', (tester) async {
    final container = await open(tester, 'guide');
    final guide = buildAiGuide(builtInSchema);
    expect(preview(tester), guide);
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.byKey(const Key('ai-copy')));
    await settle(tester);
    expect(
      (await container.read(aiGuideCopiedProvider.future))[AiAgent.claude],
      aiVersion(guide),
    );
  });

  testWidgets('ChatGPT／Gemini／Open WebUI：四個按鈕都有，並說明分享不能選對話', (tester) async {
    for (final agent in [AiAgent.chatgpt, AiAgent.gemini, AiAgent.openWebUi]) {
      await open(tester, 'day=2027-03-12', agent: agent);
      expect(find.byKey(const Key('ai-copy')), findsOneWidget);
      expect(find.byKey(const Key('ai-download')), findsOneWidget);
      expect(find.byKey(const Key('ai-file')), findsOneWidget);
      expect(find.textContaining('分享時不能選對話'), findsOneWidget);
    }
    await tester.tap(find.byKey(const Key('ai-download')));
    await settle(tester);
    expect(saved, hasLength(1));
    expect(saved.single.$2, preview(tester));
    expect(find.textContaining('已存到'), findsOneWidget);
  });

  testWidgets('畫面上方切換 AI：只影響這一頁，不改預設；規則分 AI 記錄', (tester) async {
    final container = await open(tester, 'guide');
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('ai-agent-picker')),
        matching: find.text('Gemini'),
      ),
    );
    await settle(tester);
    expect(preview(tester), buildAiGuide(builtInSchema, agent: AiAgent.gemini));
    expect(find.byKey(const Key('ai-download')), findsOneWidget);
    expect(await container.read(aiAgentProvider.future), AiAgent.claude);
    await tester.tap(find.byKey(const Key('ai-copy')));
    await settle(tester);
    final copiedMap = await container.read(aiGuideCopiedProvider.future);
    expect(copiedMap.keys, [AiAgent.gemini]);
  });

  testWidgets('Claude：四個按鈕都有，沒有「不能選對話」的說明', (tester) async {
    await open(tester, 'day=2027-03-12');
    expect(find.byKey(const Key('ai-file')), findsOneWidget);
    expect(find.byKey(const Key('ai-download')), findsOneWidget);
    expect(find.textContaining('分享時不能選對話'), findsNothing);
  });

  testWidgets('Gemini：規則叫 AI 把網址放程式碼區塊', (tester) async {
    await open(tester, 'guide', agent: AiAgent.gemini);
    expect(preview(tester), buildAiGuide(builtInSchema, agent: AiAgent.gemini));
    expect(preview(tester), contains('放進程式碼區塊'));
  });

  testWidgets('Open WebUI：資料的提醒說明取代知識庫裡的', (tester) async {
    await open(tester, 'day=2027-03-12', agent: AiAgent.openWebUi);
    expect(preview(tester), startsWith(aiReminder(agent: AiAgent.openWebUi)));
  });

  testWidgets('窄螢幕：四個 AI 的切換鈕放得下，可以選 Open WebUI', (tester) async {
    await open(tester, 'guide');
    tester.view.physicalSize = const Size(320, 700);
    await settle(tester);
    expect(tester.takeException(), isNull);
    final picker = find.byKey(const Key('ai-agent-picker'));
    expect(tester.getSize(picker).width, lessThanOrEqualTo(320));
    await tester.tap(
      find.descendant(of: picker, matching: find.text('Open WebUI')),
    );
    await settle(tester);
    expect(
      preview(tester),
      buildAiGuide(builtInSchema, agent: AiAgent.openWebUi),
    );
  });

  testWidgets('規則和資料一起要：規則放最前面', (tester) async {
    await open(tester, 'day=2027-03-12&guide');
    expect(preview(tester), startsWith(buildAiGuide(builtInSchema)));
    expect(preview(tester), contains('搭 CI100 飛東京'));
  });

  testWidgets('筆記還在讀：先顯示讀取中，讀完自動出現', (tester) async {
    final gate = Completer<void>();
    await open(
      tester,
      'day=2027-03-12',
      storage: _SlowStorage('docs/sample-trip', gate),
    );
    expect(find.text('讀取中…'), findsOneWidget);
    expect(find.byKey(const Key('ai-copy')), findsNothing);
    gate.complete();
    await waitFor(tester, find.byKey(const Key('ai-preview')));
    expect(preview(tester), contains('搭 CI100 飛東京'));
  });

  testWidgets('筆記重新讀取時不能複製，讀完才可以', (tester) async {
    final gate = Completer<void>()..complete();
    final storage = _ReloadStorage('docs/sample-trip', gate);
    final container = await open(tester, 'day=2027-03-12', storage: storage);
    FilledButton copy() =>
        tester.widget<FilledButton>(find.byKey(const Key('ai-copy')));
    expect(copy().onPressed, isNotNull);
    storage.gate = Completer<void>();
    unawaited(container.read(parsedNotesProvider.notifier).updateNotes());
    await settle(tester);
    expect(copy().onPressed, isNull);
    storage.gate.complete();
    await settle(tester, 20);
    expect(copy().onPressed, isNotNull);
  });

  testWidgets('右上角可以貼上 AI 的修改', (tester) async {
    await open(tester, 'day=2027-03-12');
    await tester.tap(find.byTooltip('貼上 AI 的修改'));
    await settle(tester);
    expect(find.byType(AiApplyScreen), findsOneWidget);
    // 換掉這頁，返回時不會又看到它
    expect(find.byType(AiProvideScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('沒選資料夾', (tester) async {
    await open(tester, 'index', vault: null);
    expect(find.text('請先選擇旅途資料夾'), findsOneWidget);
  });

  testWidgets('讀取失敗說明原因', (tester) async {
    await open(
      tester,
      'index',
      storage: _SlowStorage(
        'docs/sample-trip',
        Completer<void>()..complete(),
        error: const VaultStorageException('x.md', '壞掉了'),
      ),
    );
    await settle(tester, 40);
    expect(find.textContaining('無法讀取筆記'), findsOneWidget);
  });
}

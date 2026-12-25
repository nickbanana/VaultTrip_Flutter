import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/ai_provider.dart';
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

  @override
  Future<void> shareText(String markdown, {required String title}) async =>
      texts.add(markdown);

  @override
  Future<void> shareFile(String markdown, {required String fileName}) async =>
      fail('不該分享檔案');

  @override
  Future<void> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async => fail('不該分享檔案');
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

void main() {
  late _FakeSharer sharer;
  late List<String> copied;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    sharer = _FakeSharer();
    copied = [];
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
        ],
        child: MaterialApp(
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
      await container.read(aiGuideCopiedProvider.future),
      aiVersion(guide),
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

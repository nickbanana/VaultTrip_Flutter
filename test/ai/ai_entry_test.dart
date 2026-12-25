import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/main.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';
import 'package:vault_trip/views/settings/settings_screen.dart';

import '../support/edit_day.dart';
import '../support/fakes.dart';
import '../support/sync_vault.dart';

const _channel = MethodChannel('vault_trip/share');

List<AiRequest> _shownRequests(WidgetTester tester) =>
    tester.widget<AiProvideScreen>(find.byType(AiProvideScreen)).link.requests;

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('點連結', () {
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    String? pending;

    setUp(() {
      pending = null;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        if (call.method != 'takeLink') return null;
        final link = pending;
        pending = null;
        return link;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
    });

    Future<void> start(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [settingsProvider.overrideWith(() => FakeSettings())],
          child: const MyApp(),
        ),
      );
      await settle(tester);
    }

    Future<void> tapLink(WidgetTester tester, String url) async {
      pending = url;
      unawaited(
        messenger.handlePlatformMessage(
          _channel.name,
          _channel.codec.encodeMethodCall(const MethodCall('linkAvailable')),
          (_) {},
        ),
      );
      await settle(tester);
    }

    testWidgets('app 由連結啟動', (tester) async {
      pending = '$aiLinkBase#todos';
      await start(tester);
      expect(_shownRequests(tester), [const AiTodos()]);
    });

    testWidgets('連點好幾次不會疊起來，換成最新的', (tester) async {
      await start(tester);
      for (final what in ['index', 'todos', 'shopping']) {
        await tapLink(tester, '$aiLinkBase#$what');
      }
      expect(find.byType(AiProvideScreen, skipOffstage: false), findsOneWidget);
      expect(_shownRequests(tester), [const AiShopping()]);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.byType(AiProvideScreen), findsNothing);
    });

    testWidgets('編輯到一半收到連結，返回後內容還在', (tester) async {
      await start(tester);
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .push(
              MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: TextField()),
              ),
            ),
      );
      await settle(tester);
      await tester.enterText(find.byType(TextField), '打到一半');
      await tapLink(tester, '$aiLinkBase#index');
      expect(find.byType(AiProvideScreen), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.text('打到一半'), findsOneWidget);
    });

    testWidgets('不是蕉遊的連結不開畫面', (tester) async {
      await start(tester);
      await tapLink(tester, 'https://example.com/trip#index');
      expect(find.byType(AiProvideScreen), findsNothing);
    });
  });

  Future<void> openScreen(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(
            () => FakeSettings(Directory('docs/sample-trip').path),
          ),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
        ],
        child: MaterialApp(builder: legacyMaterialBridge, home: screen),
      ),
    );
    await settle(tester);
  }

  group('設定頁', () {
    testWidgets('複製規則與旅途總覽', (tester) async {
      await openScreen(tester, SettingsScreen());
      expect(find.text('貼進 Claude 專案的指示，設定一次就好'), findsOneWidget);
      await tester.tap(find.text('給 AI 的規則'));
      await settle(tester);
      expect(_shownRequests(tester), [const AiGuideRequest()]);
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.text('提供旅途總覽'));
      await settle(tester);
      expect(_shownRequests(tester), [const AiIndex()]);
    });

    testWidgets('規則變了提醒重新複製', (tester) async {
      await openScreen(tester, SettingsScreen());
      final copied = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      ).read(aiGuideCopiedProvider.notifier);
      await copied.markCopied(buildAiGuide(builtInSchema));
      await settle(tester);
      expect(find.text('已複製過，目前是最新的'), findsOneWidget);
      await copied.markCopied('舊規則');
      await settle(tester);
      expect(find.text('規則有更新，請重新複製'), findsOneWidget);
    });
  });

  testWidgets('待選行程頁', (tester) async {
    await openScreen(tester, const WishlistScreen());
    await tester.tap(find.byTooltip('提供給 AI'));
    await settle(tester);
    expect(_shownRequests(tester), [const AiWishlist()]);
  });

  group('行程', () {
    setUpEditDayVault();

    testWidgets('單日頁帶那一天', (tester) async {
      await openDetail(tester);
      await tester.tap(find.byKey(const Key('open-day-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('day-export')));
      await tester.pumpAndSettle();
      expect(find.text('匯出這一天'), findsOneWidget);
      await tester.tap(find.text('提供給 AI'));
      await settle(tester);
      expect(_shownRequests(tester), [
        AiDays(DateTime(2025, 10, 18), DateTime(2025, 10, 18)),
      ]);
    });

    testWidgets('行程頁帶第一天到最後一天，最多 31 天', (tester) async {
      await openDetail(
        tester,
        content:
            '## 📋 行程概要\n\n### 📆 2025/12/20（六）\n- 甲\n\n### 📆 2025/10/18（六）\n- 乙\n',
      );
      await tester.tap(find.byKey(const Key('trip-export')));
      await tester.pumpAndSettle();
      expect(find.text('匯出整份行程'), findsOneWidget);
      await tester.tap(find.text('提供給 AI'));
      await settle(tester);
      expect(_shownRequests(tester), [
        AiDays(DateTime(2025, 10, 18), DateTime(2025, 11, 17)),
      ]);
    });

    testWidgets('日期不合法就沒有「提供給 AI」', (tester) async {
      await openDetail(
        tester,
        content: '## 📋 行程概要\n\n### 📆 2025/02/30（日）\n- 甲\n',
      );
      await tester.tap(find.byKey(const Key('trip-export')));
      await tester.pumpAndSettle();
      expect(find.text('匯出整份行程'), findsOneWidget);
      expect(find.text('提供給 AI'), findsNothing);
    });
  });
}

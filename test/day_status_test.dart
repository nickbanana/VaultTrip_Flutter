import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/link.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:vault_trip/l10n/app_localizations_en.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';
import 'package:vault_trip/providers/clock_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/services/itinerary/day_progress.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_status_bar.dart';

import 'regressions/screen_harness.dart';
import 'support/fakes.dart';
import 'support/map_view.dart';
import 'support/route_fixture.dart';
import 'support/sync_vault.dart';

const _extra = '行程-0316加碼一天.md';
const _trip = '行程-東京春遊.md';

class _Launcher extends UrlLauncherPlatform {
  final urls = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    urls.add(url);
    return true;
  }
}

void main() {
  group('文字', () {
    const day =
        '- 09:00-10:00 [[P#甲]]\n- 10:30-11:00 搭地鐵\n- 11:10-11:40 **午餐**\n'
        '- 14:00-15:00 [[P#乙]]\n- 17:00-18:00 晚餐';
    for (final (now, zh, en) in [
      ('08:20', '下一站：甲，還有 40 分鐘', 'Next: 甲 in 40 min'),
      ('09:30', '在甲，14:00 到乙', 'At 甲. 乙 at 14:00'),
      ('10:10', '再 20 分鐘：搭地鐵', 'In 20 min: 搭地鐵'),
      ('10:45', '搭地鐵，11:00 抵達', '搭地鐵, arriving 11:00'),
      ('11:20', '午餐中，14:00 到乙', '午餐. 乙 at 14:00'),
      ('12:00', '空檔，離乙還有 2 小時', 'Free time. 乙 in 2 h'),
      ('12:40', '空檔，離乙還有 1 小時 20 分', 'Free time. 乙 in 1 h 20 min'),
      ('13:47', '往乙，還有 13 分鐘', 'Heading to 乙, 13 min left'),
      ('14:30', '在乙', 'At 乙'),
      ('16:00', '下一個：晚餐，還有 1 小時', 'Next: 晚餐 in 1 h'),
      ('17:30', '晚餐中', '晚餐'),
      ('18:00', '今天的行程結束了', 'Nothing left today'),
    ]) {
      test('$now $zh', () {
        final body = DayBody.parse(day);
        final parts = now.split(':').map(int.parse).toList();
        final p = dayProgress(
          route: routeOf(day),
          body: body,
          nowMinutes: parts[0] * 60 + parts[1],
        );
        expect(dayStatusText(zhL10n, p, body, stops: 2), zh);
        expect(dayStatusText(AppLocalizationsEn(), p, body, stops: 2), en);
      });
    }

    test('回今晚的飯店', () {
      const day = '- 09:00-10:00 [[P#甲]]';
      for (final (now, zh, en) in [
        (570, '在甲，之後回丙', 'At 甲, then back to 丙'),
        (700, '今天的行程結束了，今晚住丙', 'Nothing left today. Staying at 丙'),
      ]) {
        final body = DayBody.parse(day);
        final p = dayProgress(
          route: routeOf(
            day,
            hotels: (starts: [], ends: [fixtureLookup(parseLinktext('P#丙'))!]),
          ),
          body: body,
          nowMinutes: now,
        );
        expect(dayStatusText(zhL10n, p, body, stops: 1), zh);
        expect(dayStatusText(AppLocalizationsEn(), p, body, stops: 1), en);
      }
    });

    test('沒有時間的日子：站數', () {
      final body = DayBody.parse('- [[P#甲]]');
      final p = dayProgress(
        route: routeOf('- [[P#甲]]'),
        body: body,
        nowMinutes: 600,
      );
      expect(dayStatusText(zhL10n, p, body, stops: 1), '1 站');
      expect(dayStatusText(AppLocalizationsEn(), p, body, stops: 1), '1 stop');
    });
  });

  group('畫面', () {
    late Vault vault;
    var now = DateTime(2027, 3, 16, 16, 9);

    setUp(() {
      useFakeGoogleMaps();
      vault = sampleVault();
      now = DateTime(2027, 3, 16, 16, 9);
    });

    Future<void> open(
      WidgetTester tester, {
      int index = 0,
      String? path,
      Size size = const Size(900, 2400),
      double textScale = 1,
    }) => openMapView(
      tester,
      vault,
      index,
      path: path ?? _extra,
      size: size,
      textScale: textScale,
      extra: [clockProvider.overrideWithValue(() => now)],
    );

    // 計時器還在跑：結束前拿掉畫面
    Future<void> close(WidgetTester tester) =>
        tester.pumpWidget(const SizedBox());

    final line = find.byKey(const Key('timeline-now'));

    testWidgets('今天才有現在時間線與倒數；其他天是站數', (tester) async {
      await open(tester);
      expect(statusText(tester), '再 1 分鐘：搭東武線到淺草');
      expect(line, findsOneWidget);
      await tester.tap(find.byKey(const Key('day-prev')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(statusText(tester), '0 站');
      expect(line.hitTestable(), findsNothing);
      await close(tester);
    });

    testWidgets('30 秒後時間改變，狀態跟著更新', (tester) async {
      await open(tester);
      now = DateTime(2027, 3, 16, 16, 10);
      await tester.pump(const Duration(seconds: 30));
      expect(statusText(tester), '搭東武線到淺草，16:30 抵達');
      await close(tester);
    });

    testWidgets('在背景時不計時，回到前景立刻重算', (tester) async {
      await open(tester);
      void go(AppLifecycleState s) =>
          tester.binding.handleAppLifecycleStateChanged(s);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        go(s);
      }
      // 進背景後系統不再畫下一格，所以計時器要當場就停，不能等重畫
      await tester.binding.delayed(const Duration(minutes: 2));
      expect(tester.element(find.byType(DayScreen)).dirty, isFalse);
      await tester.pump();
      now = DateTime(2027, 3, 16, 16, 20);
      await tester.pump(const Duration(minutes: 2));
      expect(statusText(tester), '再 1 分鐘：搭東武線到淺草');
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        go(s);
      }
      await tester.pump();
      expect(statusText(tester), '搭東武線到淺草，16:30 抵達');
      await close(tester);
    });

    testWidgets('別的分頁蓋住時（TickerMode 關閉）不計時，回來立刻重算', (tester) async {
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await openMapView(
        tester,
        vault,
        0,
        path: _extra,
        extra: [clockProvider.overrideWithValue(() => now)],
        wrap: (child) => ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, on, _) => TickerMode(enabled: on, child: child),
        ),
      );
      shown.value = false;
      await tester.pump();
      now = DateTime(2027, 3, 16, 16, 20);
      await tester.pump(const Duration(minutes: 2));
      expect(statusText(tester), '再 1 分鐘：搭東武線到淺草');
      shown.value = true;
      await tester.pump();
      await tester.pump();
      expect(statusText(tester), '搭東武線到淺草，16:30 抵達');
      await close(tester);
    });

    testWidgets('跨過午夜：原本那頁變成站數，隔天那頁開始推算', (tester) async {
      now = DateTime(2027, 3, 15, 23, 59, 50);
      await open(tester, index: 3, path: _trip);
      expect(statusText(tester), '今天的行程結束了，今晚住示範青年旅館');
      now = DateTime(2027, 3, 16, 0, 0, 20);
      await tester.pump(const Duration(seconds: 30));
      expect(statusText(tester), '0 站');
      await tester.tap(find.byKey(const Key('day-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(statusText(tester), startsWith('下一站：築地場外市場'));
      await close(tester);
    });

    testWidgets('矮畫面打開時捲到現在；存檔後保留捲動位置', (tester) async {
      now = DateTime(2027, 3, 16, 17, 30);
      await open(tester, size: const Size(411, 700));
      final pages = tester.getRect(find.byType(PageView));
      expect(pages.contains(tester.getCenter(line)), isTrue);

      final scroll = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const Key('day-page-4')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      scroll.jumpTo(0);
      vault.write(
        _extra,
        vault.read(_extra).replaceFirst('13:00 午餐', '13:30 午餐'),
      );
      await containerOf(
        tester,
        DayScreen,
      ).read(parsedNotesProvider.notifier).updateNotes();
      await settle(tester);
      expect(scroll.pixels, 0);
      await close(tester);
    });

    testWidgets('🚆 開到下一站的大眾運輸；最後一站之後改成回今晚的飯店', (tester) async {
      final original = UrlLauncherPlatform.instance;
      final launcher = UrlLauncherPlatform.instance = _Launcher();
      addTearDown(() => UrlLauncherPlatform.instance = original);
      await open(tester);
      final button = find.byKey(const Key('day-status-directions'));
      await tester.tap(button);
      await tester.pump();
      final uri = Uri.parse(launcher.urls.single);
      expect(uri.queryParameters['destination'], contains('35.7148'));
      expect(uri.queryParameters['travelmode'], 'transit');

      now = DateTime(2027, 3, 16, 17, 30);
      await tester.pump(const Duration(seconds: 30));
      expect(statusText(tester), '在淺草寺，之後回示範青年旅館');
      expect(tester.widget<IconButton>(button).tooltip, '回今晚的飯店（大眾運輸）');
      await tester.tap(button);
      await tester.pump();
      expect(
        Uri.parse(launcher.urls.last).queryParameters['destination'],
        contains('35.72'),
      );

      // 當天退房：沒有下一站也沒有今晚的飯店，不顯示
      vault.write(
        _extra,
        vault.read(_extra).replaceFirst('退房：2027-03-17', '退房：2027-03-16'),
      );
      await containerOf(
        tester,
        DayScreen,
      ).read(parsedNotesProvider.notifier).updateNotes();
      await settle(tester);
      expect(statusText(tester), '在淺草寺');
      expect(button, findsNothing);
      await close(tester);
    });

    testWidgets('地圖上的紅點跟著推算；別天沒有', (tester) async {
      now = DateTime(2027, 3, 16, 16, 20);
      await open(tester);
      final map = routeMap(tester);
      expect(map.dot!.fraction, 0.5);
      expect(map.flowing, isTrue);
      await tester.tap(find.byKey(const Key('day-prev')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(routeMap(tester).dot, isNull);
      await close(tester);
    });

    testWidgets('時間軸檢視沒有計時器', (tester) async {
      await open(tester);
      await tester.tap(find.text('時間軸'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // 有計時器沒取消的話，測試結束時會失敗
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-status')), findsNothing);
    });

    testWidgets('360 寬、字級 2.0：倒數沒有被截掉，不溢出', (tester) async {
      now = DateTime(2027, 3, 16, 16, 35);
      await open(tester, size: const Size(360, 640), textScale: 2);
      expect(statusText(tester), '往淺草寺，還有 25 分鐘');
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(const Key('day-status-text')),
          matching: find.byType(RichText),
        ),
      );
      expect(text.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  });
}

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/widget_provider.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/services/widget/widget_backend.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/widgets/home_widget/next_item_card.dart';

class _FakeBackend implements WidgetBackend {
  bool hasWidget = true;
  final published = <List<WidgetFrame>>[];
  @override
  bool get supported => true;
  @override
  Future<bool> installed() async => hasWidget;
  @override
  Future<void> publish(List<WidgetFrame> frames) async => published.add(frames);
}

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);
  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  late Directory vault;
  late _FakeBackend backend;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_widget');
    addTearDown(() => vault.delete(recursive: true));
    File('${vault.path}/trip.md').writeAsStringSync(
      '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2027/03/12（五）\n'
      '- 09:00-10:00 早餐\n- 14:00 景點 [[景點-東京#淺草寺]]\n',
    );
    backend = _FakeBackend();
  });

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
        builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
        widgetBackendProvider.overrideWithValue(backend),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  final now = DateTime(2027, 3, 12, 8);

  test('同步：算出畫面表交給系統端', () async {
    final c = container();
    await c.read(widgetControllerProvider).sync(clock: () => now);
    final frames = backend.published.single;
    expect(frames.first.title, '早餐');
    expect(frames.first.entry!.title, '早餐');
    expect(frames.any((f) => f.title == '景點 淺草寺'), isTrue);
  });

  test('畫面表和上次一樣就不再更新；行程改了才更新', () async {
    final c = container();
    final ctl = c.read(widgetControllerProvider);
    await ctl.sync(clock: () => now);
    await ctl.sync(clock: () => now);
    expect(backend.published.length, 1);
    // 時間走到早餐中：現在用的畫面變了
    await ctl.sync(clock: () => DateTime(2027, 3, 12, 9, 30));
    expect(backend.published.length, 2);
  });

  test('桌面沒有放小工具：不畫圖，之後放上去再同步才畫', () async {
    backend.hasWidget = false;
    final c = container();
    final ctl = c.read(widgetControllerProvider);
    await ctl.sync(clock: () => now);
    expect(backend.published, isEmpty);
    backend.hasWidget = true;
    await ctl.sync(clock: () => now);
    expect(backend.published.length, 1);
  });

  test('點擊網址：項目可以還原成單日頁位置，沒有項目只開 app', () {
    final entry = WidgetEntry(
      start: now,
      end: now,
      title: 't',
      timeLabel: '',
      path: '/a b/行程 & 東京.md',
      section: '📋 行程概要',
      index: 2,
    );
    final target = decodeWidgetLaunch(
      Uri.parse(widgetLaunchUri(entry).toString()),
    );
    expect(target, (path: entry.path, section: entry.section, index: 2));
    expect(decodeWidgetLaunch(widgetLaunchUri(null)), isNull);
  });

  testWidgets('卡片：顯示小字、標題、時間，大小固定', (tester) async {
    final frame = WidgetFrame(
      from: now,
      header: '今天 3/12（五） · 下一個',
      title: '早餐',
      timeLabel: '09:00–10:00',
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: NextItemCard(frame: frame)),
      ),
    );
    expect(find.text('今天 3/12（五） · 下一個'), findsOneWidget);
    expect(find.text('早餐'), findsOneWidget);
    expect(find.text('09:00–10:00'), findsOneWidget);
    expect(tester.getSize(find.byType(NextItemCard)), widgetImageSize);
    expect(tester.takeException(), isNull);
    // 很長的標題只畫兩行，不會溢出
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: NextItemCard(
            frame: WidgetFrame(
              from: now,
              header: 'h',
              title: '很長的名稱' * 30,
              timeLabel: '09:00',
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

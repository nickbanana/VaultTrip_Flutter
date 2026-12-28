import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:vault_trip/main.dart';
import 'package:vault_trip/providers/locale_provider.dart';

final zhApp = ProviderScope(
  overrides: [initialLanguageProvider.overrideWithValue(AppLanguage.zh)],
  child: const MyApp(),
);

void main() {
  testWidgets('App 啟動後顯示首頁與導覽列', (WidgetTester tester) async {
    await tester.pumpWidget(zhApp);

    expect(find.text('首頁'), findsWidgets);
    expect(find.text('行程導覽'), findsOneWidget);
    expect(find.text('景點導覽'), findsOneWidget);
    expect(find.text('代購清單'), findsOneWidget);
    expect(find.text('設定'), findsOneWidget);
  });

  testWidgets('日期與時間選擇器是繁體中文，週日排在最前面', (WidgetTester tester) async {
    await tester.pumpWidget(zhApp);
    final context = tester.element(find.byType(NavigationBar));
    final texts = MaterialLocalizations.of(context);
    expect(texts.cancelButtonLabel, '取消');
    expect(texts.okButtonLabel, '確定');
    expect(texts.firstDayOfWeekIndex, 0);

    showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('選英文：導覽列與日期元件都是英文', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [initialLanguageProvider.overrideWithValue(AppLanguage.en)],
        child: const MyApp(),
      ),
    );
    expect(find.text('Itinerary'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('行程導覽'), findsNothing);
    final context = tester.element(find.byType(NavigationBar));
    expect(MaterialLocalizations.of(context).okButtonLabel, 'OK');
  });

  testWidgets('跟隨系統：系統是英文用英文，其他語言退回繁體中文', (WidgetTester tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('ja', 'JP')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    expect(find.text('行程導覽'), findsOneWidget);
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    await tester.pump();
    expect(find.text('Itinerary'), findsOneWidget);
  });
}

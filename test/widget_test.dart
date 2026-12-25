import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:vault_trip/main.dart';

void main() {
  testWidgets('App 啟動後顯示首頁與導覽列', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));

    expect(find.text('首頁'), findsWidgets);
    expect(find.text('行程導覽'), findsOneWidget);
    expect(find.text('景點導覽'), findsOneWidget);
    expect(find.text('代購清單'), findsOneWidget);
    expect(find.text('設定'), findsOneWidget);
  });

  testWidgets('日期與時間選擇器是繁體中文，週日排在最前面', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));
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
}

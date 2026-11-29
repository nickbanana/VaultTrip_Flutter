import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vault_trip/main.dart';

void main() {
  testWidgets('App 啟動後顯示首頁與導覽列', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MyApp()));

    expect(find.text('首頁'), findsWidgets);
    expect(find.text('行程導覽'), findsOneWidget);
    expect(find.text('景點導覽'), findsOneWidget);
    expect(find.text('筆記瀏覽'), findsOneWidget);
    expect(find.text('設定'), findsOneWidget);
  });
}

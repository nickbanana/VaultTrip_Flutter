import 'support/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';

void main() {
  Future<void> pump(WidgetTester tester, void Function(BuildContext) onTap) =>
      tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => onTap(context),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      );

  testWidgets('confirmDialog：只有按確認才是 true，取消與點外面都是 false', (tester) async {
    final results = <bool>[];
    await pump(
      tester,
      (context) async => results.add(
        await confirmDialog(
          context,
          title: '刪除？',
          message: '無法復原',
          confirmLabel: '刪除',
        ),
      ),
    );
    Future<void> answer(Future<void> Function() act) async {
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('刪除？'), findsOneWidget);
      expect(find.text('無法復原'), findsOneWidget);
      await act();
      await tester.pumpAndSettle();
    }

    await answer(() => tester.tap(find.text('刪除')));
    await answer(() => tester.tap(find.text('取消')));
    await answer(() => tester.tapAt(const Offset(5, 5)));
    expect(results, [true, false, false]);
  });

  testWidgets('showMessage：換掉目前的訊息，不排隊', (tester) async {
    var n = 0;
    await pump(
      tester,
      (context) => ScaffoldMessenger.of(context).showMessage('訊息 ${++n}'),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('訊息 1'), findsNothing);
    expect(find.text('訊息 2'), findsOneWidget);
  });
}

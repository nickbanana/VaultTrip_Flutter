import 'support/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/reminders/reminder_time.dart';
import 'package:vault_trip/widgets/itinerary/todo_edit_sheet.dart';

void main() {
  group('phoneAlarmTime', () {
    final now = DateTime(2027, 3, 14, 12, 0);

    test('24 小時內回傳時和分；過去或超過 24 小時是 null', () {
      final t = phoneAlarmTime(DateTime(2027, 3, 15, 6, 30), null, now);
      expect((t!.hour, t.minute), (6, 30));
      expect(phoneAlarmTime(DateTime(2027, 3, 14, 11, 59), null, now), isNull);
      expect(phoneAlarmTime(DateTime(2027, 3, 15, 12, 1), null, now), isNull);
    });

    test('標時區的提醒換算成手機時區的時分', () {
      final expected = DateTime.utc(2027, 3, 15, 1).toLocal(); // 10:00 JST
      final t = phoneAlarmTime(
        DateTime(2027, 3, 15, 10, 0),
        'Asia/Tokyo',
        expected.subtract(const Duration(hours: 2)),
      );
      expect((t!.hour, t.minute), (expected.hour, expected.minute));
    });
  });

  Future<void> openSheet(
    WidgetTester tester, {
    required DateTime reminder,
    PhoneAlarmCallback? onPhoneAlarm,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: const [Locale('zh', 'TW')],
        locale: testLocale,

        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showTodoEditSheet(
                context,
                text: '早班車',
                reminder: reminder,
                onPhoneAlarm: onPhoneAlarm,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('24 小時內的提醒：按「加到手機鬧鐘」送出時間、待辦內容', (tester) async {
    DateTime? gotAt;
    String? gotLabel;
    final at = DateTime.now().add(const Duration(hours: 5));
    await openSheet(
      tester,
      reminder: at,
      onPhoneAlarm: (a, zone, label) async {
        gotAt = a;
        gotLabel = label;
        return '已送出';
      },
    );
    await tester.tap(find.byKey(const Key('todo-reminder-alarm')));
    await tester.pumpAndSettle();
    expect(gotAt, at);
    expect(gotLabel, '早班車');
    // 結果顯示在面板內（SnackBar 會被 bottom sheet 蓋住）
    expect(find.byKey(const Key('todo-reminder-alarm-result')), findsOneWidget);
    expect(find.text('已送出'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('超過 24 小時：按鈕停用並說明', (tester) async {
    await openSheet(
      tester,
      reminder: DateTime.now().add(const Duration(days: 3)),
      onPhoneAlarm: (_, _, _) async => '',
    );
    final button = tester.widget<ButtonStyleButton>(
      find.byKey(const Key('todo-reminder-alarm')),
    );
    expect(button.onPressed, isNull);
    expect(find.byKey(const Key('todo-reminder-alarm-hint')), findsOneWidget);
  });

  testWidgets('沒有提供 onPhoneAlarm（非 Android）：不顯示按鈕', (tester) async {
    await openSheet(
      tester,
      reminder: DateTime.now().add(const Duration(hours: 5)),
    );
    expect(find.byKey(const Key('todo-reminder-alarm')), findsNothing);
  });
}

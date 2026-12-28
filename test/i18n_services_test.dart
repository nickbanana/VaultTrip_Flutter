import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/utils/date_format.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final zh = lookupAppLocalizations(const Locale('zh', 'TW'));

  test('桌面小工具的文字跟著語言', () {
    final now = DateTime(2027, 3, 14, 9); // 週日
    final enFrames = planWidgetFrames(const [], now, l10n: en);
    expect(enFrames.first.header, 'Today 3/14 (Sun)');
    expect(enFrames.first.title, 'Nothing planned today');
    expect(enFrames.last.header, 'Itinerary out of date');
    final zhFrames = planWidgetFrames(const [], now);
    expect(zhFrames.first.header, '今天 3/14（日）');
    expect(zhFrames.first.title, '今天沒有安排行程');
  });

  test('短日期加星期', () {
    expect(shortDateWithWeekday(zh, DateTime(2027, 3, 15)), '3/15（一）');
    expect(shortDateWithWeekday(en, DateTime(2027, 3, 15)), '3/15 (Mon)');
  });

  test('例外訊息用目前語言（activeL10n），預設繁中', () {
    expect(
      () => setExpenseRate('x: 1', 0),
      throwsA(
        isA<SchemaPatchException>().having(
          (e) => e.message,
          'message',
          '匯率必須是大於 0 的數字',
        ),
      ),
    );
    activeL10n = en;
    addTearDown(() => activeL10n = zh);
    expect(
      () => setExpenseRate('x: 1', 0),
      throwsA(
        isA<SchemaPatchException>().having(
          (e) => e.message,
          'message',
          'The exchange rate must be a number greater than 0',
        ),
      ),
    );
  });
}

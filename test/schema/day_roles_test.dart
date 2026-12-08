import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

String _yaml({
  String dayHeader = '### 📆 {年}/{月}/{日}（{星期幾}）',
  String dayExtra = '',
}) =>
    '''
schema_version: 1
notes:
  itinerary:
    sections:
      - heading: "📋 Days"
        items: day_item
  place_list:
    sections:
      - heading: "🏨 Stay"
        items: place_item
items:
  day_item:
    header: "$dayHeader"
$dayExtra
  place_item:
    header: "### {title}"
    roles:
      name: title
''';

VaultSchema _load(String yaml) => SchemaLoader().parse(yaml);

Matcher _formatError(String text) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(text)),
);

const _englishHeader = '### 📆 {y}/{m}/{d} ({w})';
const _englishRoles = '''
    roles:
      date: [y, m, d]
      weekday: w''';

const _content = '''# Trip

## 📋 Days

### 📆 2025/10/18 (Sat)
- a

### 📆 2025/10/20 (Mon)
- b
''';

void main() {
  group('單日的日期角色', () {
    test('沒寫 roles：標題有 {年}{月}{日}{星期幾} 就自動採用，且不需要改檔', () {
      final day = _load(_yaml()).dayItem;
      expect(day.dateKeys, (year: '年', month: '月', day: '日'));
      expect(day.weekdayKey, '星期幾');
      expect(day.entryTime.separator, '-');
    });

    test('內建 schema：日期角色與時間格式', () {
      final day = _load(
        File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
      ).dayItem;
      expect(day.dateKeys, (year: '年', month: '月', day: '日'));
      expect(day.weekdayKey, '星期幾');
      expect(day.entryTime.separator, '-');
    });

    test('標題沒有年月日：沒有日期角色，不報錯', () {
      final day = _load(_yaml(dayHeader: '### Day {n}')).dayItem;
      expect(day.dateKeys, isNull);
      expect(day.weekdayKey, isNull);
    });

    test('roles.date 指定英文 key', () {
      final day = _load(
        _yaml(dayHeader: _englishHeader, dayExtra: _englishRoles),
      ).dayItem;
      expect(day.dateKeys, (year: 'y', month: 'm', day: 'd'));
      expect(day.weekdayKey, 'w');
    });

    test('roles 內容不合法：指出位置', () {
      String bad(String roles) =>
          _yaml(dayHeader: _englishHeader, dayExtra: '    roles:\n$roles');
      expect(
        () => _load(bad('      date: [y, m]')),
        _formatError('items.day_item.roles.date：必須剛好三個 key'),
      );
      expect(
        () => _load(bad('      date: [y, m, x]')),
        _formatError('items.day_item.roles.date[2]：「x」不是標題行裡的 {key}'),
      );
      expect(() => _load(bad('      date: [y, m, m]')), _formatError('不可重複'));
      expect(
        () => _load(bad('      date: [y, m, d]\n      weekday: d')),
        _formatError('已經是日期的 key'),
      );
      expect(
        () => _load(bad('      name: y')),
        _formatError('items.day_item.roles.name：不支援的角色'),
      );
    });
  });

  group('entry_time', () {
    String withTime(String body) => _yaml(dayExtra: '    entry_time:\n$body');

    test('沒寫就是預設；寫了就用寫的', () {
      expect(_load(_yaml()).dayItem.entryTime.separator, '-');
      expect(
        _load(
          withTime('      format: "HH:mm"\n      separator: "~"'),
        ).dayItem.entryTime.separator,
        '~',
      );
      expect(
        _load(withTime('      format: "HH:mm"')).dayItem.entryTime.separator,
        '-',
      );
    });

    test('分隔字串可以含空白，不被 trim', () {
      expect(
        _load(withTime('      separator: " ~ "')).dayItem.entryTime.separator,
        ' ~ ',
      );
    });

    test('不合法的值：指出位置', () {
      expect(
        () => _load(withTime('      format: "h:mm a"')),
        _formatError('items.day_item.entry_time.format'),
      );
      expect(
        () => _load(withTime('      separator: "   "')),
        _formatError('items.day_item.entry_time.separator：必須是非空白的文字'),
      );
      expect(
        () => _load(withTime('      separator: "9"')),
        _formatError('不可以包含換行、數字或冒號'),
      );
      expect(
        () => _load(withTime('      separator: ":"')),
        _formatError('不可以包含換行、數字或冒號'),
      );
    });
  });

  group('不再寫死中文 key（英文 key 的 schema）', () {
    final schema = _load(
      _yaml(dayHeader: _englishHeader, dayExtra: _englishRoles),
    );
    final note =
        SchemaParser(schema).parse(filePath: 'a.md', content: _content)
            as ItineraryNote;
    final days = (note.data['📋 Days'] as List).cast<Map<String, dynamic>>();

    test('DayItemView.date / dayDateOf 靠角色取值', () {
      expect(DayItemView(schema.dayItem, days[0]).date, DateTime(2025, 10, 18));
      expect(dayDateOf(days[1], schema.dayItem), DateTime(2025, 10, 20));
    });

    test('月曆收集單日', () {
      final result = collectCalendarDays([note], schema);
      expect(
        [for (final d in result) d.date],
        [DateTime(2025, 10, 18), DateTime(2025, 10, 20)],
      );
    });

    test('新增單日：依日期插入，標題照 schema 產生（含星期幾）', () {
      final result = insertDay(
        content: _content,
        schema: schema,
        date: DateTime(2025, 10, 19),
      );
      expect(
        result,
        _content.replaceFirst('- a\n', '- a\n\n### 📆 2025/10/19 (日)\n'),
      );
      expect(
        nextDayDate(days, DateTime(2030), schema.dayItem),
        DateTime(2025, 10, 21),
      );
    });

    test('沒有日期角色：月曆沒有單日；新增單日丟例外', () {
      final noDate = _load(_yaml(dayHeader: '### Day {n}'));
      final n =
          SchemaParser(noDate).parse(
                filePath: 'a.md',
                content: '## 📋 Days\n\n### Day 1\n- x\n',
              )
              as ItineraryNote;
      expect(collectCalendarDays([n], noDate), isEmpty);
      expect(
        () => insertDay(
          content: '## 📋 Days\n\n### Day 1\n',
          schema: noDate,
          date: DateTime(2025, 10, 19),
        ),
        throwsA(isA<DayHeaderUnsupportedException>()),
      );
    });

    test('標題有日期、星期幾以外的 key：不能自動新增', () {
      final extra = _load(
        _yaml(
          dayHeader: '### {y}/{m}/{d} {place}',
          dayExtra: '    roles:\n      date: [y, m, d]',
        ),
      );
      expect(
        () => insertDay(
          content: '## 📋 Days\n\n### 2025/10/18 Tokyo\n',
          schema: extra,
          date: DateTime(2025, 10, 19),
        ),
        throwsA(isA<DayHeaderUnsupportedException>()),
      );
    });
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

void main() {
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
  final parser = SchemaParser(schema);

  List<WidgetEntry> entriesOf(String markdown) {
    final note =
        parser.parse(filePath: 'trip.md', content: markdown) as ItineraryNote;
    return collectWidgetEntries(collectCalendarDays([note], schema));
  }

  group('plainItemTitle', () {
    test('wikilink 留別名或景點名，連結留文字，去掉粗體與程式碼記號', () {
      expect(plainItemTitle('[[景點-東京#淺草寺|雷門]] 拍照'), '雷門 拍照');
      expect(plainItemTitle('[[景點-東京#淺草寺]]'), '淺草寺');
      expect(plainItemTitle('[[淺草寺]]'), '淺草寺');
      expect(
        plainItemTitle('**晚餐** [菜單](https://x.example)  `ok`'),
        '晚餐 菜單 ok',
      );
    });
  });

  group('widgetEntriesOf', () {
    test('只取有行首時間的最上層項目；全日項目與子項目不算', () {
      final entries = entriesOf('''
## 📋 行程概要

### 📆 2027/03/12（五）

- 08:30-12:50 搭飛機
  - 10:00 子項目
- 18:30 晚餐 [[景點-東京#阿美橫町|阿美橫町]]
- 住宿：飯店
''');
      expect(entries.map((e) => e.title), ['搭飛機', '晚餐 阿美橫町']);
      expect(entries.map((e) => e.timeLabel), ['08:30–12:50', '18:30']);
      expect(entries[0].start, DateTime(2027, 3, 12, 8, 30));
      expect(entries[0].end, DateTime(2027, 3, 12, 12, 50));
      // 沒有結束時間：畫 30 分鐘
      expect(entries[1].end, DateTime(2027, 3, 12, 19));
      expect(entries[0].section, '📋 行程概要');
      expect(entries[0].index, 0);
    });

    test('跨午夜的項目算到當天 24:00', () {
      final entries = entriesOf('''
## 📋 行程概要

### 📆 2027/03/13（六）

- 23:00-01:00 夜景
''');
      expect(entries.single.end, DateTime(2027, 3, 14));
    });

    test('方案：沒採用只算共用項目，採用後加上該方案的項目', () {
      const open = '''
## 📋 行程概要

### 📆 2027/03/13（六）

- 09:00 早餐
- Plan A（天氣好）：台場
  - 17:00 百合海鷗號
- Plan B（下雨）：室內
  - 16:00 逛街
''';
      expect(entriesOf(open).map((e) => e.title), ['早餐']);
      final adopted = open.replaceFirst('- Plan A', '- [x] Plan A');
      expect(entriesOf(adopted).map((e) => e.title), ['早餐', '百合海鷗號']);
    });
  });

  group('planWidgetFrames', () {
    final entries = entriesOf('''
## 📋 行程概要

### 📆 2027/03/12（五）

- 09:00-10:00 早餐
- 14:00-15:30 景點

### 📆 2027/03/14（日）

- 10:00 退房
''');

    String text(WidgetFrame f) => '${f.header}｜${f.title}｜${f.timeLabel}';

    test('開始前是「下一個」，開始後是「進行中」，都結束了顯示沒有更多', () {
      final frames = planWidgetFrames(
        entries,
        DateTime(2027, 3, 12, 7),
        days: 1,
      );
      expect(frames.map((f) => f.from), [
        DateTime(2027, 3, 12),
        DateTime(2027, 3, 12, 9),
        DateTime(2027, 3, 12, 10),
        DateTime(2027, 3, 12, 14),
        DateTime(2027, 3, 12, 15, 30),
        DateTime(2027, 3, 13),
      ]);
      expect(frames.map(text), [
        '今天 3/12（五） · 下一個｜早餐｜09:00–10:00',
        '今天 3/12（五） · 進行中｜早餐｜09:00–10:00',
        '今天 3/12（五） · 下一個｜景點｜14:00–15:30',
        '今天 3/12（五） · 進行中｜景點｜14:00–15:30',
        '今天 3/12（五）｜今天沒有更多行程｜null',
        '行程已過期｜開啟 app 更新行程｜null',
      ]);
    });

    test('跨日：沒有行程的日子顯示沒有安排，隔天再接當天的行程', () {
      final frames = planWidgetFrames(
        entries,
        DateTime(2027, 3, 12, 16),
        days: 3,
      );
      expect(frames.map(text), [
        '今天 3/12（五）｜今天沒有更多行程｜null',
        '今天 3/13（六）｜今天沒有安排行程｜null',
        '今天 3/14（日） · 下一個｜退房｜10:00',
        '今天 3/14（日） · 進行中｜退房｜10:00',
        '今天 3/14（日）｜今天沒有更多行程｜null',
        '行程已過期｜開啟 app 更新行程｜null',
      ]);
    });

    test('第一個畫面不晚於現在；過去的畫面不留', () {
      final now = DateTime(2027, 3, 12, 9, 30);
      final frames = planWidgetFrames(entries, now, days: 1);
      expect(frames.first.from, DateTime(2027, 3, 12, 9));
      expect(frames.first.header, endsWith('進行中'));
      expect(frames.first.from.isAfter(now), isFalse);
    });

    test('重疊的項目：先顯示開始較早、還沒結束的那個', () {
      final overlap = entriesOf('''
## 📋 行程概要

### 📆 2027/03/13（六）

- 09:00-10:30 早餐
- 10:00-12:00 晴空塔
''');
      final frames = planWidgetFrames(
        overlap,
        DateTime(2027, 3, 13, 10, 15),
        days: 1,
      );
      expect(frames.first.title, '早餐');
      expect(frames[1].title, '晴空塔');
      expect(frames[1].from, DateTime(2027, 3, 13, 10, 30));
    });

    test('沒有任何行程：一整天都是「沒有安排行程」', () {
      final frames = planWidgetFrames(const [], DateTime(2027, 3, 12, 8));
      expect(frames.first.title, '今天沒有安排行程');
      expect(frames.first.entry, isNull);
    });

    test('畫面數有上限', () {
      final many = [
        for (var i = 0; i < 100; i++)
          WidgetEntry(
            start: DateTime(2027, 3, 12).add(Duration(minutes: i * 10)),
            end: DateTime(2027, 3, 12).add(Duration(minutes: i * 10 + 5)),
            title: 'x$i',
            timeLabel: '',
            path: 'a.md',
            section: 's',
            index: 0,
          ),
      ];
      expect(
        planWidgetFrames(many, DateTime(2027, 3, 12)).length,
        maxWidgetFrames,
      );
    });
  });
}

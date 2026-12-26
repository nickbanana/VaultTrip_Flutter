import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/itinerary/postpone.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

import 'support/fakes.dart';

final _schema = builtInSchema;
final _date = DateTime(2027, 3, 14);

String _note(String day, [String todos = '']) =>
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2027/03/13（六）\n\n- 12:00 前一天\n\n'
    '### 📆 2027/03/14（日）\n\n$day\n'
    '${todos.isEmpty ? '' : '\n## ✅ 待辦事項\n\n$todos\n'}';

DayRef _ref(String content) {
  final note =
      SchemaParser(_schema).parse(filePath: 't.md', content: content)
          as ItineraryNote;
  return locateDayAt(
    content: content,
    schema: _schema,
    section: '📋 行程概要',
    items: (note.data['📋 行程概要'] as List).cast<Map<String, dynamic>>(),
    index: 1,
  )!;
}

({String content, bool unmatchedDeparture}) _apply(
  String content,
  Set<int> picked, {
  int minutes = 30,
  String? expected,
}) {
  final day = _ref(content);
  return postponeInFile(
    content: content,
    schema: _schema,
    day: day,
    date: _date,
    expectedBody: expected ?? dayBodyOf(resolveDay(content, _schema, day)!),
    picked: picked,
    minutes: minutes,
  );
}

List<String> _titles(PostponeDay day) => [for (final i in day.items) i.title];

void main() {
  const day =
      '- 14:30-16:40 老街散步\n  - 時間暫定\n'
      '- 11:40-12:19 特急\n  - 備案 12:40 下一班，時間暫定\n'
      '- 12:30-13:30 [[景點-東京#午餐店|午餐]]\n  - 說明\n    - 時間暫定\n'
      '- 16:50-17:29 回程\n'
      '- 23:00-01:00 夜景\n'
      '- 住宿';

  group('列出項目', () {
    final body = DayBody.parse(day);

    test('有時間的最上層項目，依時間排序', () {
      expect(_titles(postponeDay(body)), ['特急', '午餐', '老街散步', '回程', '夜景']);
    });

    test('暫定只看第一層說明，備案那行不算', () {
      expect(
        [
          for (final i in postponeDay(body).items)
            if (i.tentative) i.title,
        ],
        ['老街散步'],
      );
    });

    test('備案時間列得出來', () {
      final item = postponeDay(body).items.first;
      expect(item.alternatives.single.toString(), '12:40');
    });

    test('從某一項開始；從現在開始只留還沒開始的', () {
      final walk = postponeDay(body).items[2].index;
      expect(_titles(postponeDay(body, from: walk)), ['老街散步', '回程', '夜景']);
      expect(_titles(postponeDay(body, notBefore: 14 * 60 + 30)), [
        '老街散步',
        '回程',
        '夜景',
      ]);
      expect(_titles(postponeDay(body, notBefore: 14 * 60 + 31)), ['回程', '夜景']);
    });

    test('有方案：共用項目加選到的方案，不列方案標頭；index 是原本的', () {
      final body = DayBody.parse(
        '- 09:00 共用\n'
        '- Plan A：甲\n  - 10:00 甲一\n'
        '- Plan B：乙\n  - 11:00 乙一\n  - Plan B1：丙\n    - 13:00 丙一',
      );
      final plans = body.plansOf()!;
      final a = postponeDay(body, plan: plans.plans.first);
      expect(_titles(a), ['共用', '甲一']);
      expect(body.blocks[a.items.last.index].text, '10:00 甲一');
      final b = plans.plans.last;
      expect(_titles(postponeDay(body, plan: b, sub: b.subPlans.single)), [
        '共用',
        '乙一',
        '丙一',
      ]);
    });
  });

  group('試算', () {
    PostponePreview preview(String text, List<int> picked, int minutes) =>
        previewPostpone(
          postponeDay(DayBody.parse(text)),
          picked: picked.toSet(),
          minutes: minutes,
        );

    test('開始與結束一起延；沒有結束時間的只延開始', () {
      final p = preview('- 10:00-11:00 甲\n- 12:00 乙', [0, 1], 45);
      expect('${p.times[0]}', '10:45-11:45');
      expect('${p.times[1]}', '12:45');
    });

    test('剛好到 24:00 可以；超過、或開始到 24:00 不行；跨午夜不行', () {
      const text = '- 22:30-23:30 甲\n- 23:30 乙\n- 23:00-01:00 丙';
      final ok = preview(text, [0, 1, 2], 30);
      expect('${ok.times[0]}', '23:00-24:00');
      expect(ok.blocked.keys, unorderedEquals([1, 2]));
      expect(ok.blocked[2], contains('午夜'));
      expect(preview(text, [0], 35).blocked.keys, contains(0));
      expect(preview(text, [0], 35).times, isEmpty);
    });

    test('只標順延後新出現的重疊，頭尾相接不算', () {
      const text =
          '- 10:00-11:00 甲\n- 10:30-11:30 乙\n- 12:00-13:00 丙\n- 14:00 丁';
      expect(preview(text, [], 30).overlaps, isEmpty);
      // 甲、乙本來就重疊
      expect(preview(text, [0, 1], 30).overlaps, isEmpty);
      final late = preview(text, [1], 60).overlaps;
      expect(late.keys, [1]);
      expect(late[1]!.single.title, '丙');
    });

    test('和起點之前的項目重疊也標得出來', () {
      final day = postponeDay(
        DayBody.parse('- 10:00-10:30 甲\n- 10:45-13:00 早就開始\n- 10:50 丙'),
        from: 0,
      );
      final p = previewPostpone(day, picked: {0}, minutes: 30);
      expect(p.overlaps[0]!.single.title, '早就開始');
    });
  });

  group('寫入內容', () {
    test('只改勾選的行首時間，寫法、備案、其他文字與順序不變', () {
      final content = _note(
        '- 9:30–11:00 市場\n  - 說明\n  - 備案 10:00 另一家\n\n'
        '- 13:30 取行李\n- 12:00～13:00 午餐',
      );
      final body = DayBody.parse(
        dayBodyOf(resolveDay(content, _schema, _ref(content))!),
      );
      final lunch = postponeDay(body).items[1].index;
      final result = _apply(content, {0, lunch}, minutes: 15);
      expect(
        result.content,
        content
            .replaceFirst('9:30–11:00', '9:45–11:15')
            .replaceFirst('12:00～13:00', '12:15～13:15'),
      );
      expect(result.unmatchedDeparture, isFalse);
    });

    test('CRLF 照原樣', () {
      final content = _note('- 10:00 甲\n- 11:00 乙').replaceAll('\n', '\r\n');
      expect(
        _apply(content, {1}).content,
        content.replaceFirst('11:00', '11:30'),
      );
    });

    test('對得上的出門提醒延後同樣時間，截止日與時區不變；別的不動', () {
      final content = _note(
        '- 10:00 甲\n- 11:00 乙',
        '- [ ] 出門：甲 #出門 📅 2027-03-14 ⏰ 2027-03-14 09:00\n'
            '- [ ] 出門：乙 #出門 📅 2027-03-14 ⏰ 2027-03-14 10:00 JST\n'
            '- [ ] 別的 📅 2027-03-14 ⏰ 2027-03-14 10:00',
      );
      final result = _apply(content, {1}, minutes: 60);
      expect(
        result.content,
        content
            .replaceFirst('- 11:00 乙', '- 12:00 乙')
            .replaceFirst('10:00 JST', '11:00 JST'),
      );
      expect(result.unmatchedDeparture, isFalse);
    });

    test('提醒名稱對不上任何項目：不動並說明', () {
      final content = _note(
        '- 10:00 新名稱',
        '- [ ] 出門：舊名稱 #出門 📅 2027-03-14 ⏰ 2027-03-14 09:00',
      );
      final result = _apply(content, {0});
      expect(result.content, content.replaceFirst('10:00', '10:30'));
      expect(result.unmatchedDeparture, isTrue);
    });

    test('同名項目有兩個、只延一個：分不出提醒是哪個的，不動並說明', () {
      final content = _note(
        '- 10:00 甲\n- 15:00 甲',
        '- [ ] 出門：甲 #出門 📅 2027-03-14 ⏰ 2027-03-14 09:00',
      );
      final result = _apply(content, {1});
      expect(result.content, content.replaceFirst('15:00', '15:30'));
      expect(result.unmatchedDeparture, isTrue);
    });

    test('那天的內容和預覽時不同就不寫', () {
      final content = _note('- 10:00 甲');
      expect(
        () => _apply(content, {0}, expected: '- 10:00 甲\n- 11:00 乙'),
        throwsA(isA<DayNotFoundException>()),
      );
    });

    test('不能延的即使勾了也不寫', () {
      final content = _note('- 23:50 甲\n- 10:00 乙');
      expect(
        _apply(content, {0, 1}).content,
        content.replaceFirst('10:00', '10:30'),
      );
    });

    test('方案底下的項目：只改那一行，縮排不變', () {
      final content = _note('- Plan A：甲\n  - 10:00 一\n- Plan B：乙\n  - 10:00 一');
      final result = _apply(content, {3});
      expect(result.content, contains('- Plan A：甲\n  - 10:00 一\n'));
      expect(result.content, contains('- Plan B：乙\n  - 10:30 一\n'));
    });
  });
}

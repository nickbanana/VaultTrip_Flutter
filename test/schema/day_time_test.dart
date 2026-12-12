import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

TimeRange _t(String start, [String? end]) {
  ClockTime c(String s) {
    final p = s.split(':');
    return ClockTime.hm(int.parse(p[0]), int.parse(p[1]));
  }

  return TimeRange(c(start), end == null ? null : c(end));
}

DayBodyBlock _item(String line) => DayBody.parse(line).blocks.single;

void main() {
  group('ClockTime / TimeRange', () {
    test('format、比較、時長', () {
      expect(ClockTime.hm(9, 5).format(), '09:05');
      expect(ClockTime.hm(9, 5).format(pad: false), '9:05');
      expect(ClockTime.hm(9, 5).format(colon: '：'), '09：05');
      expect(ClockTime.hm(24, 0).format(), '24:00');
      expect(ClockTime.hm(9, 0) < ClockTime.hm(9, 1), isTrue);
      expect(_t('09:00', '10:30').duration, const Duration(minutes: 90));
      expect(_t('09:00').duration, isNull);
      expect(_t('09:00', '09:00').duration, Duration.zero);
      expect(_t('09:00', '09:00').crossesMidnight, isFalse);
      expect(_t('23:00', '01:00').crossesMidnight, isTrue);
      expect(_t('23:00', '01:00').duration, const Duration(hours: 2));
      expect(_t('09:00', '10:30'), _t('09:00', '10:30'));
    });
  });

  group('解析行首時間', () {
    void expectTime(String line, TimeRange? time, String body) {
      final block = _item(line);
      expect(block.time, time, reason: line);
      expect(block.body, body, reason: line);
    }

    test('單一時間、範圍、補零與否', () {
      expectTime('- 09:00 吃早餐', _t('09:00'), '吃早餐');
      expectTime('- 9:00 吃早餐', _t('09:00'), '吃早餐');
      expectTime('- 9:00-10:30 [[淺草寺]]', _t('09:00', '10:30'), '[[淺草寺]]');
      expectTime('- 09:00', _t('09:00'), '');
      expectTime('- 09:00   多個空白', _t('09:00'), '多個空白');
    });

    test('各種分隔與全形冒號', () {
      for (final sep in ['-', '–', '—', '~', '～', '〜', ' ~ ', ' - ']) {
        expectTime('- 09:00${sep}10:30 逛街', _t('09:00', '10:30'), '逛街');
      }
      expectTime('- 09：00–10：30 逛街', _t('09:00', '10:30'), '逛街');
    });

    test('結束可以是 24:00；結束早於開始照樣讀出', () {
      expectTime('- 22:00-24:00 夜', _t('22:00', '24:00'), '夜');
      expectTime('- 23:00-01:00 夜景', _t('23:00', '01:00'), '夜景');
      expect(_item('- 23:00-01:00 夜景').time!.crossesMidnight, isTrue);
    });

    test('不是行首時間：整行是內容', () {
      for (final line in [
        '- 晚餐 18:30',
        '- 晚餐（20:00）',
        '- 約 09:00 出發',
        '- 2:1 比分',
        '- 10:30:15 log',
        '- 9:00am 起床',
        '- 25:00 不存在',
        '- 9:60 不存在',
        '- 24:00 不能當開始',
        '- 09:00-25:00 結束不合',
        '- 09:00-10:30x 緊接字母',
        '- **09:00** 粗體',
        '- [ ] 09:00 核取方塊',
        '- 123:00 三位數',
      ]) {
        final block = _item(line);
        expect(block.time, isNull, reason: line);
        expect(block.body, block.text, reason: line);
      }
    });

    test('單一時間後面接著不是時間的連字號：只認開始', () {
      expectTime('- 09:00 - 午餐', _t('09:00'), '- 午餐');
    });

    test('子項目、tab 縮排、其他 bullet 符號', () {
      final body = DayBody.parse('- 父\n  - 09:00 子\n\t* 10:00-11:00 孫');
      expect(body.blocks[1].time, _t('09:00'));
      expect(body.blocks[2].time, _t('10:00', '11:00'));
    });

    test('原文 block 沒有時間', () {
      final raw = DayBody.parse('09:00 一段文字').blocks.single;
      expect(raw.isItem, isFalse);
      expect(raw.time, isNull);
      expect(raw.body, '');
    });

    test('景點引用：前面有時間仍是景點引用', () {
      expect(_item('- [[A]]').wholeWikilink, 'A');
      expect(_item('- 09:00 [[A]]').wholeWikilink, 'A');
      expect(_item('- 09:00-10:00 [[A]]').wholeWikilink, 'A');
      expect(_item('- 09:00 去 [[A]]').wholeWikilink, isNull);
    });
  });

  group('setTime', () {
    String set(String text, TimeRange? time, {EntryTimeSchema? schema}) {
      final body = DayBody.parse(text);
      final index = body.blocks.indexWhere((b) => b.isItem);
      return body
          .setTime(index, time, entryTime: schema ?? EntryTimeSchema.defaults)
          .toText();
    }

    test('原本沒有時間：用 schema 的格式', () {
      expect(set('- 吃早餐', _t('09:00')), '- 09:00 吃早餐');
      expect(set('- 吃早餐', _t('09:00', '10:30')), '- 09:00-10:30 吃早餐');
      expect(set('- ', _t('09:00')), '- 09:00');
      expect(
        set(
          '- 吃',
          _t('09:00', '10:30'),
          schema: const EntryTimeSchema(separator: ' ~ '),
        ),
        '- 09:00 ~ 10:30 吃',
      );
      expect(set('  * 吃', _t('09:00')), '  * 09:00 吃');
    });

    test('原本沒有時間，內容含句子裡的時間也不受影響', () {
      expect(set('- 晚餐（20:00）', _t('18:00')), '- 18:00 晚餐（20:00）');
    });

    test('改既有時間：沿用該行的寫法', () {
      expect(set('- 9:00 ~ 10:30 逛', _t('09:30', '11:00')), '- 9:30 ~ 11:00 逛');
      expect(set('- 09：00–10：30 逛', _t('09:30', '11:00')), '- 09：30–11：00 逛');
      expect(set('- 09:00   逛', _t('10:00')), '- 10:00   逛');
    });

    test('原本只有開始、加上結束：分隔用 schema；拿掉結束', () {
      expect(set('- 9:00 逛', _t('09:00', '10:00')), '- 9:00-10:00 逛');
      expect(set('- 09:00-10:00 逛', _t('09:00')), '- 09:00 逛');
    });

    test('清除時間：移除時間與其後空白，內容不動', () {
      expect(set('- 09:00-10:30   逛街', null), '- 逛街');
      expect(set('- 09:00', null), '- ');
      expect(set('- 逛街', null), '- 逛街');
    });

    test('值相同（寫法不同也算）回傳同一個 DayBody', () {
      final body = DayBody.parse('- 9:00 ~ 10:30 逛');
      expect(identical(body.setTime(0, _t('09:00', '10:30')), body), isTrue);
      final none = DayBody.parse('- 逛');
      expect(identical(none.setTime(0, null), none), isTrue);
    });

    test('除了行首那一段，其餘逐字不變', () {
      const text =
          '\n- 早餐  \n  - 子項目\n\n| 表 |\n| - |\n\n- 9:00-10:00 午餐 \t\n    * 孫\n\n';
      final body = DayBody.parse(text);
      expect(body.toText(), text);
      final next = body.setTime(3, _t('09:30', '10:00'));
      expect(next.toText(), text.replaceFirst('9:00-10:00', '9:30-10:00'));
      final added = body.setTime(0, _t('08:00'));
      expect(added.toText(), text.replaceFirst('- 早餐  ', '- 08:00 早餐  '));
    });

    test('每次修改後仍可解析成同樣的時間', () {
      for (final time in [_t('00:00'), _t('09:05', '24:00'), _t('23:59')]) {
        final body = DayBody.parse('- 吃').setTime(0, time);
        expect(body.blocks.single.time, time);
        expect(body.blocks.single.body, '吃');
      }
    });
  });

  group('setItemBody', () {
    String body(String text, String next, {int index = 0}) =>
        DayBody.parse(text).setItemBody(index, next).toText();

    test('有時間：保留時間與它後面的空白，只換內容', () {
      expect(body('- 09:00-10:30 吃', '喝'), '- 09:00-10:30 喝');
      expect(body('- 9:00 ~ 10:30   吃', '喝'), '- 9:00 ~ 10:30   喝');
      expect(body('  * 09:00 吃', ''), '  * 09:00 ');
    });

    test('時間後面本來沒有內容：補一個空白', () {
      expect(body('- 09:00', '吃'), '- 09:00 吃');
      expect(body('- 09:00', ''), '- 09:00');
    });

    test('沒有時間：等同 setItemText，換行被去掉', () {
      expect(body('- 吃', '喝\n酒'), '- 喝 酒');
      expect(body('- 吃', ''), '- ');
    });

    test('改內容後時間不變', () {
      final next = DayBody.parse('- 09:00-10:30 吃').setItemBody(0, '喝');
      expect(next.blocks.single.time, _t('09:00', '10:30'));
      expect(next.blocks.single.body, '喝');
    });
  });

  group('suggestedStart', () {
    ClockTime suggest(String text, int index) =>
        DayBody.parse(text).suggestedStart(index);

    test('前面沒有時間：09:00', () {
      expect(suggest('- a\n- b', 1), ClockTime.hm(9, 0));
      expect(suggest('- 10:00 a\n- b', 0), ClockTime.hm(9, 0));
    });

    test('接在前一個有時間項目的結束之後；沒有結束就加一小時', () {
      expect(suggest('- 09:00-10:30 a\n- b', 1), ClockTime.hm(10, 30));
      expect(suggest('- 09:00 a\n- b', 1), ClockTime.hm(10, 0));
    });

    test('取最近的一個，略過沒有時間的與子項目', () {
      expect(
        suggest('- 09:00-10:00 a\n  - 15:00-16:00 子\n- 備註\n- b', 3),
        ClockTime.hm(10, 0),
      );
    });

    test('太晚：不超過 23:59', () {
      expect(suggest('- 22:00-24:00 a\n- b', 1), ClockTime.hm(23, 59));
      expect(suggest('- 23:30 a\n- b', 1), ClockTime.hm(23, 59));
    });

    test('跨午夜的項目略過：往前找上一個沒跨午夜的，都沒有就是 09:00', () {
      expect(
        suggest('- 09:00-10:00 a\n- 23:00-01:00 b\n- c', 2),
        ClockTime.hm(10, 0),
      );
      expect(suggest('- 23:00-01:00 a\n- b', 1), ClockTime.hm(9, 0));
    });
  });

  group('sortByTime', () {
    String sorted(String text) => DayBody.parse(text).sortByTime().toText();

    test('已排序：回傳同一個，isSortedByTime 為 true', () {
      final body = DayBody.parse('- 09:00 a\n- 10:00 b\n- 無時間\n- 11:00 c');
      expect(body.isSortedByTime(), isTrue);
      expect(identical(body.sortByTime(), body), isTrue);
    });

    test('完全反序', () {
      expect(
        sorted('- 11:00 c\n- 10:00 b\n- 09:00 a'),
        '- 09:00 a\n- 10:00 b\n- 11:00 c',
      );
    });

    test('相同開始時間：維持原本順序', () {
      expect(
        sorted('- 10:00 x\n- 09:00 a\n- 10:00 y\n- 09:00 b'),
        '- 09:00 a\n- 09:00 b\n- 10:00 x\n- 10:00 y',
      );
    });

    test('沒有時間的項目與原文 block 不動', () {
      expect(
        sorted('- 10:00 A\n- 備註\n表格\n- 09:00 B'),
        '- 09:00 B\n- 備註\n表格\n- 10:00 A',
      );
    });

    test('子項目跟著父項目', () {
      expect(
        sorted('- 10:00 A\n  - a1\n  - 09:00 a2\n- 09:30 B\n  - b1'),
        '- 09:30 B\n  - b1\n- 10:00 A\n  - a1\n  - 09:00 a2',
      );
    });

    test('空行留在位置上，版面形狀不變', () {
      expect(
        sorted('- 10:00 A\n\n- 09:00 B\n- 08:00 C\n\n\n- 無'),
        '- 08:00 C\n\n- 09:00 B\n- 10:00 A\n\n\n- 無',
      );
    });

    test('最上層以外的時間不參與：沒有最上層時間就不動', () {
      final body = DayBody.parse('- 父\n  - 10:00 a\n  - 09:00 b');
      expect(body.isSortedByTime(), isTrue);
      expect(identical(body.sortByTime(), body), isTrue);
    });

    test('排序後 block 的 id 不變', () {
      final body = DayBody.parse('- 10:00 A\n- 09:00 B');
      final next = body.sortByTime();
      expect([for (final b in next.blocks) b.id], [1, 0]);
    });

    test('沒有任何內容', () {
      final body = DayBody.parse('');
      expect(body.isSortedByTime(), isTrue);
      expect(identical(body.sortByTime(), body), isTrue);
    });
  });

  group('findOverlaps', () {
    List<(int, int)> overlaps(String text) =>
        DayBody.parse(text).findOverlaps();

    test('重疊、包含', () {
      expect(overlaps('- 09:00-10:30 a\n- 10:00-11:00 b'), [(0, 1)]);
      expect(overlaps('- 09:00-12:00 a\n- 10:00-11:00 b'), [(0, 1)]);
    });

    test('頭尾相接不算', () {
      expect(overlaps('- 09:00-10:00 a\n- 10:00-11:00 b'), isEmpty);
    });

    test('沒有結束時間、跨午夜、時長 0 的略過', () {
      expect(overlaps('- 09:00 a\n- 09:00-10:00 b'), isEmpty);
      expect(overlaps('- 23:00-01:00 a\n- 23:30-23:45 b'), isEmpty);
      expect(overlaps('- 09:30-09:30 a\n- 09:00-10:00 b'), isEmpty);
    });

    test('只看最上層；回傳 block index，依順序', () {
      expect(
        overlaps(
          '- 09:00-10:00 a\n  - 09:00-10:00 子\n- 備註\n- 09:30-10:30 b\n- 09:45-11:00 c',
        ),
        [(0, 3), (0, 4), (3, 4)],
      );
    });
  });

  test('真實樣本：每一天的內容 parse → toText 逐字相同', () {
    final schema = SchemaLoader().parse(
      File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
    );
    final note =
        SchemaParser(schema).parse(
              filePath: 'itinerary_sample.md',
              content: File(
                'test/fixtures/sample_trip/itinerary_sample.md',
              ).readAsStringSync(),
            )
            as ItineraryNote;
    final days = note.data.values.whereType<List>().expand((l) => l);
    var checked = 0;
    for (final day in days.cast<Map<String, dynamic>>()) {
      final content = day[SchemaParser.itemContentKey] as String? ?? '';
      final body = DayBody.parse(content);
      expect(body.toText(), content);
      // 樣本的時間多半在句子裡，不應被誤判成行首時間
      for (final block in body.blocks) {
        if (block.time != null) expect(block.text, matches(RegExp(r'^\d')));
      }
      checked++;
    }
    expect(checked, greaterThan(0));
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';

DayBody b(String s) => DayBody.parse(s);

TimeRange at(int hour) => TimeRange(ClockTime.hm(hour, 0));

void main() {
  group('取出與移除一個單位', () {
    test('縮排的續行文字跟著項目', () {
      final x = b('- 09:00 甲\n  續行\n  - 說明\n- 10:00 乙');
      expect(x.unitLines(0), ['- 09:00 甲', '  續行', '  - 說明']);
      expect(x.removeUnit(0).toText(), '- 10:00 乙');
    });

    test('子項目後面的續行文字也跟著，之後的子項目不會漏掉', () {
      final x = b('- 甲\n  - 說明\n    續行\n  - 說明二\n- 乙');
      expect(x.unitLines(0), ['- 甲', '  - 說明', '    續行', '  - 說明二']);
      expect(x.removeUnit(0).toText(), '- 乙');
    });

    test('沒縮排的原文、隔一個空行的原文不跟著走', () {
      expect(b('- 甲\n段落').unitLines(0), ['- 甲']);
      expect(b('- 甲\n\n  段落').unitLines(0), ['- 甲']);
    });

    test('單位中間的空行留著，結尾的不算', () {
      expect(b('- 甲\n\n  - 說明\n\n- 乙').unitLines(0), ['- 甲', '', '  - 說明']);
    });

    test('方案底下的項目：拿掉外層縮排', () {
      final x = b('- Plan A：晴\n  - 09:00 甲\n    - 說明\n- Plan B：雨');
      expect(x.unitLines(1), ['- 09:00 甲', '  - 說明']);
      expect(x.removeUnit(1).toText(), '- Plan A：晴\n- Plan B：雨');
    });
  });

  test('插入位置：第一個比較晚的項目之前，否則最後一個有時間的之後', () {
    final day = b('- 09:00 甲\n- 12:00-13:00 乙\n  - 說明\n- 住宿 [[丙]]');
    expect(day.insertionIndex(at(8)), 0);
    expect(day.insertionIndex(at(9)), 1);
    expect(day.insertionIndex(at(10)), 1);
    expect(day.insertionIndex(at(14)), 3);
    expect(day.insertionIndex(null), 4);
    expect(b('- 住宿').insertionIndex(at(9)), 1);
    expect(b('').insertionIndex(null), 0);
  });

  test('插入位置：最後一個有時間的項目有續行文字時，放在續行之後', () {
    expect(b('- 09:00 甲\n  續行\n- 住宿').insertionIndex(at(10)), 2);
  });

  test('插入：空行與其他文字不變', () {
    expect(
      b('- 甲\n\n- 乙').insertUnit(1, ['- 丙', '  - 丁']).toText(),
      '- 甲\n- 丙\n  - 丁\n\n- 乙',
    );
    expect(b('').insertUnit(0, ['- 丙']).toText(), '- 丙');
    expect(b('- 甲').insertUnit(0, ['- 丙']).toText(), '- 丙\n- 甲');
  });

  test('插入的 block 編號不和原本的重複', () {
    final x = b('- 甲\n- 乙').insertUnit(1, ['- 丙', '  - 丁']);
    expect(x.blocks.map((e) => e.id).toSet(), hasLength(4));
  });

  test('Tab 單位插進空白縮排的一天：時間軸仍認得所有最上層項目', () {
    final x = b(
      '- 09:00 甲\n  - 說明\n- 11:00 乙',
    ).insertUnit(2, ['- 10:00 丙', '\t- 說明']);
    expect(timelineEventsOf(x).map((e) => e.index), [0, 2, 4]);
  });

  group('續行文字後面緊接著沒縮排的文字', () {
    test('只帶走縮排的續行', () {
      final x = b('- 09:00 甲\n- 10:00 乙\n  續行\n沒縮排\n- 11:00 丙');
      expect(x.unitLines(1), ['- 10:00 乙', '  續行']);
      expect(x.removeUnit(1).toText(), '- 09:00 甲\n沒縮排\n- 11:00 丙');
    });

    test('插入時不會把項目和它的續行拆開', () {
      expect(
        b(
          '- 09:00 甲\n  續行\n沒縮排\n- 住宿',
        ).placeUnit(at(10), ['- 10:00 丙']).toText(),
        '- 09:00 甲\n  續行\n- 10:00 丙\n沒縮排\n- 住宿',
      );
    });
  });

  test('方案標頭', () {
    final x = b('- Plan A：晴\n  - Plan B1（雨）：甲\n- Planning');
    expect([for (var i = 0; i < 3; i++) x.isPlanLine(i)], [true, true, false]);
  });

  test('範例旅途：每個最上層項目取出再插回原位，文字行不變', () {
    final schema = SchemaLoader().parse(
      File('docs/sample-trip/schema.yml').readAsStringSync(),
    );
    final days = findDayBlocks(
      File('docs/sample-trip/行程-東京春遊.md').readAsStringSync(),
      schema,
    );
    expect(days, hasLength(4));
    List<String> lines(DayBody x) => [
      for (final l in x.toText().split('\n'))
        if (l.trim().isNotEmpty) l,
    ];
    for (final day in days) {
      final body = b(dayBodyOf(day));
      for (var i = 0; i < body.blocks.length; i = body.attachedEnd(i)) {
        final back = body.removeUnit(i).insertUnit(i, body.unitLines(i));
        expect(lines(back), lines(body));
      }
    }
  });
}

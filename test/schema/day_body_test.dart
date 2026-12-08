import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';

DayBody p(String text) => DayBody.parse(text);

List<String> texts(DayBody body) => [
  for (final b in body.blocks) b.isItem ? '${b.indent}|${b.text}' : 'RAW',
];

void main() {
  group('切 block 再接回逐字相同', () {
    for (final text in [
      '',
      '\n',
      '\n\n',
      '- a',
      '- a\n',
      '\n- a\n\n\n- b\n\n',
      '* a\n+ b\n- c',
      '- a\n  - b\n    - c\n- d',
      '\t- a\n\t\t- b',
      '- a\n續行\n  - b',
      '| 表 | 格 |\n|---|---|\n| 1 | 2 |\n\n---\n\n段落\n\n- a',
      '-沒有空白\n1. 編號\n- ',
      '- a   \n  \n- b\t',
      '  \n- a',
    ]) {
      test(text.replaceAll('\n', '⏎').replaceAll('\t', '→'), () {
        expect(p(text).toText(), text);
      });
    }

    test('範例行程的每一天', () {
      final schema = SchemaLoader().parse(
        File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
      );
      final content = File(
        'test/fixtures/sample_trip/itinerary_sample.md',
      ).readAsStringSync();
      final days = findDayBlocks(content, schema);
      expect(days, isNotEmpty);
      for (final day in days) {
        final body = dayBodyOf(day);
        expect(p(body).toText(), body);
      }
    });
  });

  group('切法', () {
    test('項目、原文、空行', () {
      final body = p('\n- 早餐 [[A]]\n  - 子項\n\n| 表 |\n| 格 |\n\n---\n* 星號');
      expect(body.preamble, ['']);
      expect(texts(body), ['|早餐 [[A]]', '  |子項', 'RAW', 'RAW', '|星號']);
      expect(body.blocks[2].lines, ['| 表 |', '| 格 |']);
      expect(body.blocks[3].lines, ['---']);
      expect(body.blocks[1].gap, ['']);
    });

    test('--- 與編號清單是原文；整行只有一個連結才是景點引用', () {
      final body = p('---\n1. 編號\n- [[清單#景點|景點]]\n- 吃 [[清單#景點|景點]]');
      expect(body.blocks[0].kind, DayBlockKind.raw);
      expect(body.blocks[0].lines, ['---', '1. 編號']);
      expect(body.blocks[1].wholeWikilink, '清單#景點|景點');
      expect(body.blocks[2].wholeWikilink, isNull);
    });
  });

  group('編輯', () {
    test('改文字只換 bullet 之後的部分，保留縮排與符號；換行被去掉', () {
      final body = p('- a\n  * b\n- c');
      expect(body.setItemText(1, '新\n字').toText(), '- a\n  * 新 字\n- c');
    });

    test('新增：接在子項目之後，沿用符號與縮排，空行位置不變', () {
      final body = p('* a\n  * a1\n\n* b');
      final added = body.insertItemAfter(0, 'x');
      expect(added.toText(), '* a\n  * a1\n* x\n\n* b');
      expect(added.insertedIndex(0), 2);
      expect(
        body.insertItemAfter(1, 'x').toText(),
        '* a\n  * a1\n  * x\n\n* b',
      );
    });

    test('新增：接在最後、原文之後、空內容', () {
      expect(
        p('- a\n  - b').insertItemAfter(null, 'x').toText(),
        '- a\n  - b\n  - x',
      );
      expect(
        p('  - a\n\n表').insertItemAfter(1, 'x').toText(),
        '  - a\n\n表\n- x',
      );
      expect(p('').insertItemAfter(null, 'x').toText(), '- x');
    });

    test('刪除：連同子項目；前面沒有空行時承接後面的空行', () {
      final body = p('- a\n\n- b\n  - b1\n\n- c');
      expect(body.childCount(1), 1);
      expect(body.deleteUnit(1).toText(), '- a\n\n- c');
      expect(p('- a\n- b\n\n- c').deleteUnit(1).toText(), '- a\n\n- c');
      expect(p('- a').deleteUnit(0).toText(), '');
      expect(p('表\n\n- a').deleteUnit(0).toText(), '- a');
    });

    test('原文 block 可以刪除', () {
      expect(p('- a\n\n---\n\n- b').deleteUnit(1).toText(), '- a\n\n- b');
    });
  });

  group('排序', () {
    test('同層整段對調，空行留在原位置', () {
      final body = p('- a\n  - a1\n\n- b\n- c');
      expect(body.moveDown(0).toText(), '- b\n\n- a\n  - a1\n- c');
      expect(p('- a\n  - a1\n- b').moveUp(2).toText(), '- b\n- a\n  - a1');
    });

    test('不能移出父層、不能移到最前或最後之外', () {
      final body = p('- a\n  - a1\n  - a2\n- b');
      expect(body.canMoveUp(0), isFalse);
      expect(body.canMoveUp(1), isFalse);
      expect(body.canMoveDown(1), isTrue);
      expect(body.canMoveDown(2), isFalse);
      expect(body.canMoveDown(3), isFalse);
      expect(body.moveDown(1).toText(), '- a\n  - a2\n  - a1\n- b');
    });

    test('原文可以跟項目對調', () {
      expect(p('- a\n表\n- b').moveUp(1).toText(), '表\n- a\n- b');
      expect(p('- a\n表\n- b').moveDown(1).toText(), '- a\n- b\n表');
    });
  });

  group('縮排', () {
    test('縮排連同子項目，取消縮排後與原文相同', () {
      const text = '- a\n- b\n  - b1\n- c';
      final indented = p(text).indent(1);
      expect(indented.toText(), '- a\n  - b\n    - b1\n- c');
      expect(indented.outdent(1).toText(), text);
    });

    test('第一個項目與接在原文之後的項目不能縮排；最外層不能取消縮排', () {
      final body = p('- a\n表\n- b');
      expect(body.canIndent(0), isFalse);
      expect(body.canIndent(2), isFalse);
      expect(body.canOutdent(0), isFalse);
      expect(p('- a\n    - b').canIndent(1), isFalse); // 已經比前一個深
    });

    test('縮排單位沿用檔案：tab、四個空白；沒有縮排時用兩個空白', () {
      expect(p('- a\n\t- b\n- c').indent(2).toText(), '- a\n\t- b\n\t- c');
      expect(
        p('- a\n    - b\n- c').indent(2).toText(),
        '- a\n    - b\n    - c',
      );
      expect(p('- a\n- b').indent(1).toText(), '- a\n  - b');
    });
  });
}

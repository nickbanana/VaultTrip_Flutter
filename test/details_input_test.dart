import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/widgets/itinerary/details_input.dart';

TextEditingValue v(String text, int a, [int? b]) => TextEditingValue(
  text: text,
  selection: TextSelection(baseOffset: a, extentOffset: b ?? a),
);

void main() {
  group('KeepIndentFormatter', () {
    const f = KeepIndentFormatter();

    test('Enter 換行沿用上一行的縮排', () {
      final out = f.formatEditUpdate(v('a\n  b', 5), v('a\n  b\n', 6));
      expect(out.text, 'a\n  b\n  ');
      expect(out.selection.baseOffset, 8);
    });

    test('上一行沒有縮排：不動', () {
      final out = f.formatEditUpdate(v('ab', 2), v('ab\n', 3));
      expect(out.text, 'ab\n');
    });

    test('一般輸入不受影響', () {
      final out = f.formatEditUpdate(v('  a', 3), v('  ab', 4));
      expect(out.text, '  ab');
    });
  });

  group('縮排與取消縮排', () {
    test('游標所在那一行縮排一層', () {
      final out = indentSelectedLines(v('a\nb\nc', 3));
      expect(out.text, 'a\n  b\nc');
      expect(out.selection.baseOffset, 5);
    });

    test('選取多行：每一行都縮排，空行不動', () {
      final out = indentSelectedLines(v('a\n\nb\nc', 0, 5));
      expect(out.text, '  a\n\n  b\nc');
    });

    test('取消縮排：拿掉最多兩個空白；一個空白也拿得掉', () {
      expect(outdentSelectedLines(v('    a', 6)).text, '  a');
      expect(outdentSelectedLines(v(' a', 2)).text, 'a');
      expect(outdentSelectedLines(v('a', 1)).text, 'a');
      expect(outdentSelectedLines(v('\ta', 2)).text, 'a');
    });

    test('只作用在碰到的那一行', () {
      final out = outdentSelectedLines(v('  a\n  b\n  c', 7));
      expect(out.text, '  a\nb\n  c');
    });
  });

  group('insertAtSelection', () {
    test('在游標處插入', () {
      final out = insertAtSelection(v('ab', 1), '[[x]]');
      expect(out.text, 'a[[x]]b');
      expect(out.selection.baseOffset, 6);
    });

    test('有選取就取代選取的文字', () {
      expect(insertAtSelection(v('abc', 0, 2), '[[x]]').text, '[[x]]c');
    });

    test('沒有游標：接在最後', () {
      final out = insertAtSelection(
        const TextEditingValue(text: 'a\nb'),
        '[[x]]',
      );
      expect(out.text, 'a\nb[[x]]');
    });
  });
}

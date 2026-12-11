import 'package:flutter/services.dart';

/// 按 Enter 換行時，新的一行沿用上一行的縮排（連續寫同一層不用重複縮排）
class KeepIndentFormatter extends TextInputFormatter {
  const KeepIndentFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cursor = newValue.selection.baseOffset;
    if (newValue.text.length != oldValue.text.length + 1 ||
        !newValue.selection.isCollapsed ||
        cursor <= 0 ||
        newValue.text[cursor - 1] != '\n') {
      return newValue;
    }
    final before = newValue.text.substring(0, cursor - 1);
    final line = before.substring(before.lastIndexOf('\n') + 1);
    final lead = line.substring(0, line.length - line.trimLeft().length);
    if (lead.isEmpty) return newValue;
    return TextEditingValue(
      text: newValue.text.replaceRange(cursor, cursor, lead),
      selection: TextSelection.collapsed(offset: cursor + lead.length),
    );
  }
}

/// 縮排一層用的空白數
const int detailsIndentStep = 2;

/// 游標（或選取範圍）碰到的每一行縮排一層（空行不動）。回傳新的文字與選取。
TextEditingValue indentSelectedLines(TextEditingValue value) =>
    _mapLines(value, (line) => line.trim().isEmpty ? line : '  $line');

/// 游標（或選取範圍）碰到的每一行取消一層縮排（最多拿掉兩個空白或一個 Tab）
TextEditingValue outdentSelectedLines(TextEditingValue value) =>
    _mapLines(value, (line) {
      if (line.startsWith('\t')) return line.substring(1);
      var cut = 0;
      while (cut < detailsIndentStep && cut < line.length && line[cut] == ' ') {
        cut++;
      }
      return line.substring(cut);
    });

TextEditingValue _mapLines(
  TextEditingValue value,
  String Function(String line) change,
) {
  final text = value.text;
  final sel = value.selection;
  final a = (sel.isValid ? sel.start : text.length).clamp(0, text.length);
  final b = (sel.isValid ? sel.end : text.length).clamp(0, text.length);
  final from = text.lastIndexOf('\n', a > 0 ? a - 1 : 0);
  final startOfFirst = a == 0 ? 0 : (from == -1 ? 0 : from + 1);
  // 選取到行首（不含換行本身）時，不把下一行算進去
  final endRef = b > a && text[b - 1] == '\n' ? b - 1 : b;
  final nl = text.indexOf('\n', endRef);
  final endOfLast = nl == -1 ? text.length : nl;
  final region = text.substring(startOfFirst, endOfLast);
  final lines = region.split('\n');
  final changed = lines.map(change).toList();
  final newRegion = changed.join('\n');
  final delta = newRegion.length - region.length;
  final newText = text.replaceRange(startOfFirst, endOfLast, newRegion);
  // 游標：第一行前的位置不動，其餘依總長度變化調整
  final firstDelta = changed.first.length - lines.first.length;
  final newStart = (a + firstDelta).clamp(startOfFirst, newText.length);
  final newEnd = (b + delta).clamp(newStart, newText.length);
  return TextEditingValue(
    text: newText,
    selection: TextSelection(baseOffset: newStart, extentOffset: newEnd),
  );
}

/// 在游標處插入 [text]（有選取就取代選取的文字）；沒有游標（還沒點過輸入框）就接在最後
TextEditingValue insertAtSelection(TextEditingValue value, String text) {
  final selection = value.selection;
  final length = value.text.length;
  final start = selection.isValid ? selection.start.clamp(0, length) : length;
  final end = selection.isValid ? selection.end.clamp(start, length) : length;
  return TextEditingValue(
    text: value.text.replaceRange(start, end, text),
    selection: TextSelection.collapsed(offset: start + text.length),
  );
}

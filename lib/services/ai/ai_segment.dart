import 'dart:convert';

import 'ai_link.dart';

/// 可以修改的段落：`@@蕉遊 <段落名稱> v=<版本碼>` 到 `@@蕉遊 end`
const String aiSegmentMark = '@@蕉遊';

/// 只供參考、不接受修改的內容
const String aiReferenceMark = '@@參考';

String _lf(String text) => text.replaceAll('\r\n', '\n');

/// 原文的版本碼：32 位元 FNV-1a，8 位十六進位。只用來看出內容有沒有改過，
/// 同樣的內容永遠得到同樣的值，所以不必記錄給過 AI 什麼。
String aiVersion(String raw) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(_lf(raw))) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// 筆記在連結與段落名稱裡的寫法：路徑去掉 `.md`
String aiNoteName(String path) =>
    path.endsWith('.md') ? path.substring(0, path.length - 3) : path;

String dayTarget(DateTime date) => 'day/${aiDate(date)}';

String sectionTarget(String notePath, String heading) =>
    'section/${aiNoteName(notePath)}#$heading';

String placeTarget(String listPath, String name) =>
    'place/${aiNoteName(listPath)}#$name';

String wishTarget(String name) => 'wish/$name';

/// 包成可以修改的段落。[raw] 是檔案原文（算版本碼用），[shown] 是隱藏欄位後的文字。
String wrapSegment({
  required String target,
  required String raw,
  required String shown,
}) =>
    '$aiSegmentMark $target v=${aiVersion(raw)}\n${_lf(shown)}\n$aiSegmentMark end';

/// 包成只供參考的內容
String wrapReference(String title, String body) =>
    '$aiReferenceMark $title（不能修改）\n${_lf(body)}\n$aiReferenceMark end';

// 讀 `flutter test --file-reporter json:<檔>` 的輸出，產生 GitHub Actions 的
// 執行摘要（Markdown）：通過／失敗／略過數量，以及失敗測試的名稱與錯誤。
//
// 用法：dart run tool/test_summary.dart test-results.json >> $GITHUB_STEP_SUMMARY
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('用法：dart run tool/test_summary.dart <json 檔>');
    exit(64);
  }
  final file = File(args.first);
  if (!file.existsSync()) {
    stdout.writeln('## 測試結果\n\n找不到 `${args.first}`，測試可能在執行前就中斷了。');
    return;
  }

  final names = <int, String>{};
  final hiddenOrLoading = <int>{};
  final printed = <int, StringBuffer>{};
  final failed = <int, String>{}; // testID -> 錯誤訊息
  var passed = 0;
  var skipped = 0;

  for (final line in file.readAsLinesSync()) {
    if (line.trim().isEmpty) continue;
    final Map<String, dynamic> e;
    try {
      e = jsonDecode(line) as Map<String, dynamic>;
    } on FormatException {
      continue;
    }
    switch (e['type']) {
      case 'testStart':
        final t = e['test'] as Map<String, dynamic>;
        final id = t['id'] as int;
        names[id] = t['name'] as String;
        if ((t['name'] as String).startsWith('loading ')) {
          hiddenOrLoading.add(id);
        }
      case 'print':
        final id = e['testID'] as int;
        (printed[id] ??= StringBuffer()).writeln(e['message']);
      case 'error':
        final id = e['testID'] as int;
        failed[id] = '${e['error']}'.trim();
      case 'testDone':
        final id = e['testID'] as int;
        if (e['hidden'] == true && !failed.containsKey(id)) continue;
        if (e['skipped'] == true) {
          skipped++;
        } else if (e['result'] != 'success') {
          failed.putIfAbsent(id, () => '${e['result']}');
        } else if (!failed.containsKey(id)) {
          passed++;
        }
    }
  }

  final failCount = failed.length;
  final b = StringBuffer()
    ..writeln('## 測試結果：${failCount == 0 ? '✅ 全部通過' : '❌ $failCount 個失敗'}')
    ..writeln()
    ..writeln('| 通過 | 失敗 | 略過 |')
    ..writeln('|---:|---:|---:|')
    ..writeln('| $passed | $failCount | $skipped |');
  if (failCount > 0) {
    b
      ..writeln()
      ..writeln('### 失敗的測試');
    for (final entry in failed.entries) {
      b
        ..writeln()
        ..writeln(
          '<details open><summary>${_esc(names[entry.key] ?? '?')}'
          '</summary>',
        )
        ..writeln()
        ..writeln('```')
        ..writeln(_clip(_detail(entry.value, printed[entry.key])))
        ..writeln('```')
        ..writeln('</details>');
    }
  }
  stdout.write(b);
}

/// widget 測試的錯誤只有一句「See exception logs above」，真正的內容在 print 事件裡
String _detail(String error, StringBuffer? output) => output == null
    ? error
    : '$error\n\n${'$output'.trim()}';

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _clip(String s) {
  const max = 1500;
  return s.length <= max ? s : '${s.substring(0, max)}…（已截斷）';
}

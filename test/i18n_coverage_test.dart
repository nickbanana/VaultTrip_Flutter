import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 可以留在畫面程式裡的中文：寫進筆記的資料或檔名，不是介面文字
const _data = {'委託人.md', '円', '日圓', '台幣', '韓元', '美金', '歐元', '港幣', '泰銖'};

/// 刻意維持繁中的（docs/i18n.md）：PDF 的標題（匯出內容）、schema.yml 的檢查訊息
const _staysChinese = [r'行程 ${formatDate(', r'分隔符號${p.substring('];

void main() {
  test('lib/views、lib/widgets 沒有寫死的中文介面文字', () {
    final literal = RegExp(
      r"'((?:[^'\\]|\\.)*[\u4e00-\u9fff](?:[^'\\]|\\.)*)'",
    );
    final found = <String>[];
    for (final dir in ['lib/views', 'lib/widgets']) {
      for (final file
          in Directory(dir)
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))) {
        for (final (i, line) in file.readAsLinesSync().indexed) {
          final code = line.replaceFirst(RegExp(r'(^|\s)//.*'), '');
          if (code.contains('debugPrint')) continue;
          for (final m in literal.allMatches(code)) {
            final text = m[1]!;
            if (_data.contains(text) || _staysChinese.any(text.startsWith)) {
              continue;
            }
            found.add('${file.path}:${i + 1}: $text');
          }
        }
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('英文有翻完每一個字串', () {
    Set<String> keys(String path) =>
        (jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>).keys
            .where((k) => !k.startsWith('@'))
            .toSet();
    expect(
      keys('lib/l10n/app_zh.arb').difference(keys('lib/l10n/app_en.arb')),
      isEmpty,
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_diff.dart';

String _join(List<AiDiffLine> diff, AiDiffKind side) => [
  for (final d in diff)
    if (d.kind == AiDiffKind.same || d.kind == side) d.text,
].join('\n');

/// `=甲`、`-乙`、`+丙`
String _show(String before, String after) {
  final diff = diffLines(before, after);
  expect(_join(diff, AiDiffKind.removed), before);
  expect(_join(diff, AiDiffKind.added), after);
  return [
    for (final d in diff)
      '${switch (d.kind) {
        AiDiffKind.same => '=',
        AiDiffKind.removed => '-',
        AiDiffKind.added => '+',
      }}${d.text}',
  ].join(' ');
}

void main() {
  test('逐行差異', () {
    expect(_show('甲\n乙', '甲\n乙'), '=甲 =乙');
    expect(_show('甲\n乙\n丙', '甲\n丁\n丙'), '=甲 -乙 +丁 =丙');
    expect(_show('甲\n丙', '甲\n乙\n丙'), '=甲 +乙 =丙');
    expect(_show('甲\n乙\n丙', '甲\n丙'), '=甲 -乙 =丙');
    expect(_show('甲\n乙\n丙\n丁', '甲\n丁\n乙\n丙'), '=甲 +丁 =乙 =丙 -丁');
    // 連續改兩行：先列刪掉的，再列新增的
    expect(_show('甲\n乙', '丙\n丁'), '-甲 -乙 +丙 +丁');
    expect(_show('甲\n甲\n甲', '甲\n甲'), '=甲 =甲 -甲');
  });

  test('空字串算沒有任何一行', () {
    expect(diffLines('', ''), isEmpty);
    expect(diffLines('', '甲').map((d) => d.kind), [AiDiffKind.added]);
    expect(diffLines('甲', '').map((d) => d.kind), [AiDiffKind.removed]);
  });

  test('很長的內容也很快', () {
    final before = [for (var i = 0; i < 2000; i++) '第 $i 行'];
    final after = [...before]..[1000] = '改';
    final watch = Stopwatch()..start();
    final diff = diffLines(before.join('\n'), after.join('\n'));
    expect(diff.where((d) => d.kind != AiDiffKind.same), hasLength(2));
    // 全部不同：不算共同部分，也不能卡住
    diffLines(before.join('\n'), [for (final l in before) '$l！'].join('\n'));
    diffLines(
      [for (var i = 0; i < 5000; i++) 'a$i'].join('\n'),
      [for (var i = 0; i < 5000; i++) 'b$i'].join('\n'),
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  group('新增的網址', () {
    List<String> hosts(String before, String after) => [
      for (final u in newUrls(before, after)) u.host,
    ];

    for (final (text, host) in [
      ('看 https://example.com/a 這裡', 'example.com'),
      ('![](https://img.example.com/a.png?c=1)', 'img.example.com'),
      ('[官網](https://example.com/a)', 'example.com'),
      ('<https://example.com>', 'example.com'),
      ('HTTPS://Example.com/a', 'example.com'),
      ('[x](//evil.example/a)', 'evil.example'),
      ('[x]( <https://evil.example/a b> "t")', 'evil.example'),
      ('[x]: https://evil.example/a', 'evil.example'),
      ('[google](https://google.com@evil.example/)', 'evil.example'),
      ('- 網址：https://example.com/，好吃', 'example.com'),
      ('看 www.example.com/a', 'www.example.com'),
      ('![](https&#58;//evil.example/a)', 'evil.example'),
      ('![](https&#x3a;//evil.example/a)', 'evil.example'),
      ('![](https&colon;//evil.example/a)', 'evil.example'),
      (r'![](\/\/evil.example/a)', 'evil.example'),
      (r'![](/\evil.example/a)', 'evil.example'),
      (r'![](\\evil.example/a)', 'evil.example'),
      ('<img src="//evil.example/a">', 'evil.example'),
      ("<img src='//evil.example/a'>", 'evil.example'),
      ('<img src=//evil.example/a>', 'evil.example'),
      ('<img src="https:/evil.example/a">', 'evil.example'),
    ]) {
      test(text, () => expect(hosts('', text), [host]));
    }

    test('原本就有的不算；只換參數也算新的', () {
      const url = 'https://example.com/a?x=1';
      expect(hosts('網址：$url', '改成 [官網]($url) 了'), isEmpty);
      expect(hosts(url, 'https://example.com/a?x=2'), ['example.com']);
    });

    test('沒有網域的協定顯示協定', () {
      expect(hosts('', '[開啟](obsidian://open?vault=x)'), ['open']);
      expect(hosts('', '[寫信](mailto:a@evil.example)'), ['mailto:']);
    });

    test('內部連結與相對路徑不算', () {
      expect(hosts('', '[[景點-東京#淺草寺]] [說明](附件/a.md) 10:30 12/3'), isEmpty);
      expect(hosts('', r'路徑 C:\a\b、註://、9:00//10:00'), isEmpty);
    });

    test('同一個網址只列一次', () {
      expect(hosts('', 'https://a.example https://a.example'), ['a.example']);
    });
  });
}

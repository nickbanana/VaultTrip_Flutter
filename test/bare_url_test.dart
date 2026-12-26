import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as m;
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/widgets/markdown/bare_url_syntax.dart';

import 'regressions/screen_harness.dart';
import 'support/fakes.dart';
import 'support/sync_vault.dart';

void main() {
  /// [text] 裡的連結：文字與開啟的網址
  List<(String, String)> links(String text) {
    final found = <(String, String)>[];
    void walk(m.Node node) {
      if (node is! m.Element) return;
      if (node.tag == 'a') {
        found.add((node.textContent, node.attributes['href']!));
      }
      node.children?.forEach(walk);
    }

    m.Document(
      extensionSet: m.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
      inlineSyntaxes: [BareUrlSyntax()],
    ).parseInline(text).forEach(walk);
    return found;
  }

  const url = 'https://example.com/item?a=1&b=2';

  test('全形冒號、中文字、空白、括號後面的網址都認得', () {
    for (final text in ['網址：$url', '看$url', '網址: $url', url, '($url)']) {
      expect(links(text), [(url, url)], reason: text);
    }
  });

  test('後面的標點不算網址', () {
    for (final tail in ['，備註', '。', '.', '）', ' 和別的', '、']) {
      expect(links('網址：$url$tail'), [(url, url)], reason: tail);
    }
    const wiki = 'https://ja.wikipedia.org/wiki/A_(B)';
    expect(links('（$wiki）'), [(wiki, wiki)]);
  });

  test('已經編碼的不再編碼；沒編碼的中日文編碼後開啟', () {
    const encoded = 'https://example.com/%E6%9D%B1';
    expect(links('網址：$encoded'), [(encoded, encoded)]);
    expect(links('https://example.com/東'), [
      ('https://example.com/東', encoded),
    ]);
  });

  test('既有寫法不變：Markdown 連結、程式碼、英文字後面', () {
    expect(links('[官網]($url)'), [('官網', url)]);
    expect(links('<https://example.com/x>'), [
      ('https://example.com/x', 'https://example.com/x'),
    ]);
    expect(links('`$url`'), isEmpty);
    expect(links('x$url'), isEmpty);
  });

  testWidgets('單日頁的代購：卡片與內文的網址都點得開', (tester) async {
    useFakeGoogleMaps();
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          opened.add((call.arguments as Map)['url'] as String);
        }
        return true;
      },
    );
    const content =
        '## 📋 行程概要\n\n### 📆 2027/02/22（一）\n\n- [[景點-箱根#甲]]\n\n'
        '## 🛍️ 購物/代購事項\n\n- [ ] 馬克杯\n  - 地點：[[景點-箱根]]\n'
        '  - 日期：2027-02-22\n  - 網址：$url\n';
    final vault = Vault.create()
      ..write('22.md', content)
      ..write('景點-箱根.md', '## 🏨 住宿\n\n### 甲\n- 備註：\n');
    await vault.pump(
      tester,
      DayScreen(
        note: itineraryOf(content, '22.md'),
        section: '📋 行程概要',
        index: 0,
      ),
    );
    await tester.tap(find.byTooltip(url));
    await settle(tester);
    expect(opened, [url]);
    await tester.tapOnText(find.textRange.ofSubstring(url));
    await settle(tester);
    expect(opened, [url, url]);
    expect(find.byType(DayScreen), findsOneWidget);
  });
}

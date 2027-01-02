// 用 markdown_widget 底層的解析器驗證結果
// ignore_for_file: depend_on_referenced_packages

import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as m;
import 'package:vault_trip/services/wikilink/wikilink_preprocessor.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

/// 用 App 實際使用的 markdown 解析器處理，取出所有內部連結的（顯示文字, 目標）
List<(String, String)> linksIn(String markdown) {
  final nodes = m.Document(
    extensionSet: m.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  ).parseLines(preprocessWikiLinks(markdown).split('\n'));
  final links = <(String, String)>[];
  void walk(m.Node node) {
    if (node is! m.Element) return;
    if (node.tag == 'a') {
      final target = decodeWikiLinkHref(node.attributes['href']!);
      if (target != null) links.add((node.textContent, target.link));
    }
    node.children?.forEach(walk);
  }

  nodes.forEach(walk);
  return links;
}

void main() {
  group('轉換', () {
    test('路徑、檔名、alias', () {
      expect(linksIn('住 [[預定資訊/住宿]]，去 [[川越]] 與 [[川越|小江戶]]'), [
        ('預定資訊/住宿', '預定資訊/住宿'),
        ('川越', '川越'),
        ('小江戶', '川越'),
      ]);
    });

    test('輸出格式', () {
      expect(
        preprocessWikiLinks('[[上野]]'),
        '[上野](obsidian-link:${Uri.encodeComponent('上野')})',
      );
    });

    test('錨點、中文與 emoji、引用區塊內', () {
      const link = '附錄/預約須知與注意事項#🚆 Sunrise 出雲 臥鋪列車｜備案整理';
      expect(linksIn('> 若臥鋪票未成功，請參見 [[$link]]'), [
        ('附錄/預約須知與注意事項 > 🚆 Sunrise 出雲 臥鋪列車｜備案整理', link),
      ]);
    });

    test('檔名含底線、括號等 markdown 特殊字元', () {
      expect(linksIn('[[東京市區_池袋_等等]] 與 [[a (b) *c* ~d~ [e] (f]]'), [
        ('東京市區_池袋_等等', '東京市區_池袋_等等'),
        ('a (b) *c* ~d~ [e] (f', 'a (b) *c* ~d~ [e] (f'),
      ]);
    });

    test('alias 內的特殊字元不會被當成語法', () {
      expect(linksIn('[[川越|**不是粗體** `x` <b>]]'), [('**不是粗體** `x` <b>', '川越')]);
    });

    test('目標含 % 可還原', () {
      expect(linksIn('[[折扣 50%25]]'), [('折扣 50%25', '折扣 50%25')]);
    });

    test(r'表格內的 \|', () {
      expect(linksIn('| 地點 | 備註 |\n| --- | --- |\n| [[川越\\|小江戶]] | [[上野]] |'), [
        ('小江戶', '川越'),
        ('上野', '上野'),
      ]);
    });

    test('本頁標題', () {
      expect(linksIn('[[#備案]]'), [('備案', '#備案')]);
    });

    test('保留 CRLF', () {
      expect(
        preprocessWikiLinks('a\r\n[[b]]\r\n'),
        contains('](obsidian-link:b)\r\n'),
      );
    });
  });

  group('嵌入的圖片', () {
    test('轉成 markdown 圖片：尺寸略過，空白與括號編碼', () {
      final href = encodeWikiLinkHref(parseLinktext('附件/地 圖(1).png'));
      expect(
        preprocessWikiLinks('前 ![[附件/地 圖(1).png|300]] 後'),
        '前 ![地 圖(1).png]($href) 後',
      );
    });

    test('程式碼裡的不轉', () {
      for (final text in ['```\n![[a.png]]\n```', '`![[a.png]]`']) {
        expect(preprocessWikiLinks(text), text);
      }
    });

    test('驚嘆號跳脫時是文字加連結，不是圖片', () {
      expect(
        preprocessWikiLinks(r'\![[a.png]]'),
        r'\![a.png](obsidian-link:a.png)',
      );
    });
  });

  group('不轉換', () {
    void expectUnchanged(String markdown) =>
        expect(preprocessWikiLinks(markdown), markdown);

    test('嵌入', () => expectUnchanged('![[川越#交通|300]] ![[川越]]'));

    test('空的或未結束的連結', () => expectUnchanged('[[]] [[ ]] [[川越] [[川越'));
    test('跳脫', () => expectUnchanged(r'\[[川越]]'));
    test('行內 code', () => expectUnchanged('`[[川越]]` 與 ``a ` [[上野]]``'));
    test('圍籬程式碼區塊', () {
      expectUnchanged('```\n[[川越]]\n```');
      expectUnchanged('~~~md\n[[川越]]\n```\n[[上野]]\n~~~');
      expectUnchanged('````\n```\n[[川越]]\n````');
      expectUnchanged('> ```\n> [[川越]]\n> ```');
      expectUnchanged('- ```\n  [[川越]]\n  ```');
      expectUnchanged('```\r\n[[川越]]\r\n```\r\n');
    });
  });

  group('程式碼前後仍會轉換', () {
    test('行內 code 與未配對的反引號', () {
      expect(linksIn('`[[A]]` [[B]]'), [('B', 'B')]);
      expect(linksIn('未配對 ` [[B]]'), [('B', 'B')]);
    });

    test('圍籬結束後', () {
      expect(linksIn('```\n[[A]]\n```\n[[B]]'), [('B', 'B')]);
      expect(linksIn('> ```\n> [[A]]\n\n[[B]]'), [('B', 'B')]);
    });

    test('嵌入後', () {
      expect(linksIn('![[A]] [[B]]'), [('B', 'B')]);
    });
  });

  test('decodeWikiLinkHref 忽略一般網址', () {
    expect(decodeWikiLinkHref('https://example.com'), isNull);
    final target = decodeWikiLinkHref(
      encodeWikiLinkHref(parseLinktext('a/b#c#d|e')),
    )!;
    expect(target.path, 'a/b');
    expect(target.subpath, '#c#d');
  });
}

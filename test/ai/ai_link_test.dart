import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_link.dart';

const _base = aiLinkBase;

AiLink _parse(String fragment) => parseAiLink(Uri.parse('$_base#$fragment'))!;

void main() {
  test('連結的路徑和 Android 設定、網站檔案一致；兩版不同', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final release = gradle.indexOf('"appLinkPath"] = "$aiReleaseLinkPath"');
    final debug = gradle.indexOf('"appLinkPath"] = "$aiTestLinkPath"');
    expect(release, isNot(-1));
    expect(debug, greaterThan(gradle.indexOf('debug {')));
    for (final path in [aiReleaseLinkPath, aiTestLinkPath]) {
      expect(File('docs/app-link/site$path/index.html').existsSync(), isTrue);
    }
    // 測試跑的是 debug
    expect(aiLinkPath, aiTestLinkPath);
  });

  final requests = <AiRequest>[
    const AiIndex(),
    AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 20)),
    AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 22)),
    const AiSection('旅途/行程-東京', '🛍️ 購物/代購事項'),
    const AiSection('行程-東京', '航班 #1'),
    const AiTodos(),
    const AiShopping(),
    const AiStays(),
    const AiPlaces(),
    const AiPlaces(unscheduled: true),
    const AiPlaces(list: '景點-東京'),
    const AiPlaces(list: '旅途/景點-東京', unscheduled: true),
    const AiPlace('景點-東京', 'A&B=C (本店) 100%'),
    const AiWishlist(),
    const AiWish('谷根千散步)'),
    const AiCode('3f9a1c'),
    const AiCode('00b07e', unscheduled: true),
    const AiGuideRequest(),
  ];

  for (final request in requests) {
    test('產生後解回來相同：$request', () {
      final uri = buildAiLink([request]);
      expect('$uri', startsWith('$_base#'));
      expect('$uri', isNot(matches(RegExp(r'[ ()]'))));
      final link = parseAiLink(uri)!;
      expect(link.requests, [request]);
      expect(link.unknown, isEmpty);
    });
  }

  test('多個請求合併後解回來相同', () {
    final many = [
      AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 20)),
      const AiTodos(),
      const AiPlaces(list: '景點-東京', unscheduled: true),
    ];
    expect(parseAiLink(buildAiLink(many))!.requests, many);
  });

  test('中文沒有編碼也認得', () {
    final link = _parse('day=2027-02-20&todos&places=景點-東京&unscheduled');
    expect(link.requests, [
      AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 20)),
      const AiTodos(),
      const AiPlaces(list: '景點-東京', unscheduled: true),
    ]);
    expect(link.unknown, isEmpty);
  });

  test('代號：大寫、黏了標點、和別的合併都認得；格式不對列為看不懂', () {
    expect(_parse('k=3F9A1C）').requests, [const AiCode('3f9a1c')]);
    expect(_parse('day=2027-02-20&k=3f9a1c&k=b07e42。').requests, [
      AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 20)),
      const AiCode('3f9a1c'),
      const AiCode('b07e42'),
    ]);
    for (final bad in ['k=', 'k=3f9a', 'k=xyzxyz', 'k=3f9a1c07']) {
      expect(_parse(bad).unknown, [bad]);
    }
  });

  test('代號固定，不同項目不同', () {
    const todo = AiSection('行程-東京', '待辦');
    expect(aiCodeOf(todo), aiCodeOf(const AiSection('行程-東京', '待辦')));
    expect(aiCodeOf(todo), matches(RegExp(r'^[0-9a-f]{6}$')));
    expect(aiCodeOf(todo), isNot(aiCodeOf(const AiSection('行程-大阪', '待辦'))));
  });

  test('重複的請求只留一個', () {
    expect(_parse('todos&todos').requests, [const AiTodos()]);
  });

  test('起訖顛倒時對調', () {
    expect(_parse('day=2027-02-22..2027-02-20').requests, [
      AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 22)),
    ]);
  });

  test('最多 31 天', () {
    expect(_parse('day=2027-03-01..2027-03-31').unknown, isEmpty);
    expect(_parse('day=2027-03-01..2027-04-01').unknown, [
      'day=2027-03-01..2027-04-01',
    ]);
  });

  for (final bad in ['day=2027-02-30', 'day=', 'section=只有筆記', 'place=#名稱']) {
    test('不完整或不合法列為看不懂：$bad', () {
      expect(_parse(bad).unknown, [bad]);
    });
  }

  for (final tail in [')', '。', '，', '.', ')。']) {
    test('結尾多了「$tail」', () {
      expect(_parse('day=2027-02-20$tail').requests, [
        AiDays(DateTime(2027, 2, 20), DateTime(2027, 2, 20)),
      ]);
      expect(_parse('index$tail').requests, [const AiIndex()]);
      expect(_parse('index$tail').unknown, isEmpty);
    });
  }

  test('全部看不懂就給總覽，並列出看不懂的', () {
    final link = _parse('foo=1');
    expect(link.requests, [const AiIndex()]);
    expect(link.unknown, ['foo=1']);
  });

  test('沒有參數就給總覽', () {
    for (final url in [_base, '$_base#', '$_base/']) {
      final link = parseAiLink(Uri.parse(url))!;
      expect(link.requests, [const AiIndex()]);
      expect(link.unknown, isEmpty);
    }
  });

  test('編碼壞掉不丟例外', () {
    // 不完整的 UTF-8
    final link = _parse('wish=%E4%B8&todos');
    expect(link.requests, [const AiTodos()]);
    expect(link.unknown, ['wish=%E4%B8']);
  });

  test('別的網域、路徑、協定不處理', () {
    for (final url in [
      'https://example.com/trip#index',
      'https://nickbanana.github.io/other#index',
      'http://nickbanana.github.io$aiLinkPath#index',
      // 另一版的連結
      'https://nickbanana.github.io$aiReleaseLinkPath#index',
    ]) {
      expect(parseAiLink(Uri.parse(url)), isNull);
    }
  });

  group('分享進來的文字裡的連結', () {
    test('單純的連結、前後有文字、換行都找得到', () {
      for (final text in [
        '$_base#day=2027-03-12',
        '看這個 $_base#day=2027-03-12 謝謝',
        '$_base#day=2027-03-12\n',
      ]) {
        final link = findAiLinkInText(text)!;
        expect(
          link.requests.single,
          AiDays(DateTime(2027, 3, 12), DateTime(2027, 3, 12)),
        );
      }
    });

    test('Markdown 連結不會把括號吃進去', () {
      expect(
        findAiLinkInText('[3/12]($_base#index)')!.requests.single,
        const AiIndex(),
      );
    });

    test('別的網址、沒有網址都回 null（地圖分享照舊）', () {
      expect(findAiLinkInText('https://maps.app.goo.gl/abc'), isNull);
      expect(
        findAiLinkInText('https://nickbanana.github.io/other#index'),
        isNull,
      );
      expect(findAiLinkInText('沒有網址'), isNull);
    });
  });
}

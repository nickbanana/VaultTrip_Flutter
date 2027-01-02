import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

const _dir = 'docs/sample-trip';
const _files = [
  '行程-東京春遊.md',
  '行程-0316加碼一天.md',
  '景點-東京.md',
  '代購清單.md',
  '委託人.md',
  '候選行程-東京.md',
  '待選行程/谷根千散步.md',
  '待選行程/川越一日.md',
];

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

AiVaultData _vault([Map<String, String> extra = const {}]) {
  final contents = {
    for (final f in _files) f: File('$_dir/$f').readAsStringSync(),
    ...extra,
  };
  final parser = SchemaParser(_schema);
  return AiVaultData(
    notes: [
      for (final e in contents.entries)
        parser.parse(filePath: e.key, content: e.value),
    ],
    contents: contents,
    schema: _schema,
    index: VaultLinkIndex(filePaths: contents.keys),
    wishlistFolder: '待選行程',
  );
}

AiExport _export(
  List<AiRequest> requests, {
  AiVaultData? data,
  AiExportOptions options = const AiExportOptions(),
}) => buildAiExport(
  data: data ?? _vault(),
  requests: requests,
  options: options,
  reminder: '【提醒】',
);

AiDays _days(int from, [int? to]) =>
    AiDays(DateTime(2027, 3, from), DateTime(2027, 3, to ?? from));

String _lf(String s) => s.replaceAll('\r\n', '\n');

/// 段落名稱 → 內容
Map<String, String> _segments(String text) => {
  for (final m in RegExp(
    r'^@@蕉遊 (.+) v=[0-9a-f]{8}\n([\s\S]*?)\n@@蕉遊 end$',
    multiLine: true,
  ).allMatches(text))
    m.group(1)!: m.group(2)!,
};

void main() {
  test('提醒放在最前面', () {
    expect(_export([_days(12)]).text, startsWith('【提醒】\n'));
  });

  test('單日：完整原文，附引用景點的地址', () {
    final result = _export([_days(12)]);
    final day = findDayBlocks(
      File('$_dir/行程-東京春遊.md').readAsStringSync(),
      _schema,
    ).first;
    expect(_segments(result.text), {'day/2027-03-12': _lf(day.raw)});
    expect(result.text, contains('v=${aiVersion(day.raw)}'));
    expect(result.text, contains('筆記：行程-東京春遊\n@@蕉遊 day/2027-03-12'));
    final reference = result.text.split('@@參考 景點（不能修改）').last;
    expect(reference, contains('淺草寺'));
    expect(reference, contains('台東區淺草 2-3-1'));
    expect(result.titles, ['3/12（五）']);
    expect(result.missing, isEmpty);
  });

  test('介面是英文：畫面標題與找不到的提示是英文，給 AI 的文字不變', () {
    final requests = [
      _days(12),
      const AiIndex(),
      const AiTodos(),
      const AiStays(),
      const AiShopping(),
      const AiWishlist(),
      const AiPlaces(),
      const AiPlaces(unscheduled: true),
      const AiWish('沒有這個'),
      const AiCode('000000'),
    ];
    final zh = _export(requests);
    activeL10n = lookupAppLocalizations(const Locale('en'));
    addTearDown(() => activeL10n = zhL10n);
    final en = _export(requests);

    expect(en.text, zh.text);
    expect(zh.titles, containsAll(['3/12（五）', '旅途總覽', '景點 景點-東京，還沒排的']));
    expect(en.titles, [
      '3/12 (Fri)',
      'Trip overview',
      'To-dos',
      'Stays',
      'Shopping',
      'Wishlist',
      'Places: 景點-東京',
      'Places: 景點-東京 (unscheduled)',
    ]);
    expect(zh.missing, ['待選行程 沒有這個', '代號 000000（名稱可能改過，請重新提供總覽）']);
    expect(en.missing, [
      'Wishlist 沒有這個',
      'Code 000000 (it may have been renamed; share the overview again)',
    ]);
  });

  test('單日：可以不附景點', () {
    final result = _export(
      [_days(12)],
      options: const AiExportOptions(
        includePlaceRefs: false,
        includeDayInfo: false,
      ),
    );
    expect(result.text, isNot(contains('@@參考')));
  });

  /// 「當天的其他資訊」那一塊；沒有為 null
  String? dayInfo(AiExport result) => RegExp(
    r'@@參考 當天的其他資訊（不能修改）\n([\s\S]*?)\n@@參考 end',
  ).firstMatch(result.text)?.group(1);

  test('單日：附上當天的住宿、航班與交通，只有寫到那天的', () {
    final result = _export([_days(12)]);
    final info = dayInfo(result)!;
    expect(info, contains('示範飯店'));
    expect(info, contains('去程：3/12'));
    expect(info, isNot(contains('回程')));
    expect(info, contains('成田機場 → 京成電鐵'));
    expect(info, isNot(contains('東京車站 → 成田機場')));
    expect(info, isNot(contains('自己想吃的零食')));
    expect(info, contains('訂房代碼：〔已隱藏1〕'));
    expect(result.text, isNot(contains('DEMO-12345')));
    expect(result.bookingCodes, 1);
    // 只供參考，不能修改；附代號讓 AI 拿可以改的版本
    expect(_segments(result.text).keys, ['day/2027-03-12']);
    expect(info, contains('接在 $aiLinkBase# 後面'));
    expect(info, isNot(contains('%')));
    final codes = RegExp(r'k=([0-9a-f]{6})').allMatches(info).toList();
    expect(codes, hasLength(3));
    for (final m in codes) {
      final section = _export([AiCode(m.group(1)!)]);
      expect(section.missing, isEmpty);
      expect(_segments(section.text), hasLength(1));
    }
  });

  test('住宿：中間的晚上沒寫日期也算，退房當天也算，之後就沒有', () {
    expect(dayInfo(_export([_days(13)])), contains('示範飯店'));
    expect(dayInfo(_export([_days(15)])), contains('示範飯店'));
    expect(dayInfo(_export([_days(16)])) ?? '', isNot(contains('示範飯店')));
  });

  test('連續幾天：同一項只列一次', () {
    final info = dayInfo(_export([_days(12, 15)]))!;
    expect('- 示範飯店'.allMatches(info), hasLength(1));
    expect('Suica 通用'.allMatches(info), hasLength(1));
    expect(info, contains('回程'));
  });

  test('住宿寫在別的筆記也找得到；一天一檔的區塊沒寫日期也附上', () {
    final data = _vault({
      '0401.md':
          '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n- 甲\n\n## 🚇 交通安排\n\n- 搭公車去\n',
      '0402.md':
          '## 📋 行程概要\n\n### 📆 2027/04/02（五）\n\n- 乙\n\n## 🛏️ 住宿\n\n- 京都旅館\n  - 入住：2027-04-01\n  - 退房：2027-04-03\n',
    });
    final info = dayInfo(
      _export([AiDays(DateTime(2027, 4, 1), DateTime(2027, 4, 1))], data: data),
    )!;
    expect(info, contains('京都旅館'));
    expect(info, contains('搭公車去'));
  });

  test('同時要了全部住宿，就不在參考裡重複', () {
    final result = _export([_days(12), const AiStays()]);
    expect(
      _segments(result.text).keys,
      containsAll(['day/2027-03-12', 'section/行程-東京春遊#🛏️ 住宿']),
    );
    expect(dayInfo(result), isNot(contains('示範飯店')));
    expect(result.titles, ['3/12（五）', '住宿']);
  });

  test('多天：列出還沒有的日期', () {
    final result = _export([_days(14, 17)]);
    expect(_segments(result.text).keys, [
      'day/2027-03-14',
      'day/2027-03-15',
      'day/2027-03-16',
    ]);
    expect(result.text, contains('還沒有這天：2027-03-17'));
    expect(result.missing, ['2027-03-17']);
  });

  test('同一天在兩份筆記：都輸出並寫明在哪一份', () {
    final result = _export(
      [_days(12)],
      data: _vault({
        '旅途/另一份.md': '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n\n- 甲\n',
      }),
    );
    expect('@@蕉遊 day/2027-03-12'.allMatches(result.text), hasLength(2));
    expect(result.text, contains('筆記：行程-東京春遊\n@@蕉遊'));
    expect(result.text, contains('筆記：旅途/另一份\n@@蕉遊'));
  });

  test('區塊：預設隱藏訂房代碼，可以關掉', () {
    const request = AiSection('行程-東京春遊', '🛏️ 住宿');
    final hidden = _export([request]);
    expect(
      _segments(hidden.text)['section/行程-東京春遊#🛏️ 住宿'],
      contains('訂房代碼：〔已隱藏1〕'),
    );
    expect(hidden.text, isNot(contains('DEMO-12345')));
    expect(hidden.bookingCodes, 1);
    final shown = _export([
      request,
    ], options: const AiExportOptions(hideBookingCodes: false));
    expect(shown.text, contains('DEMO-12345'));
    expect(shown.bookingCodes, 1);
  });

  test('景點清單的文字區塊也拿得到', () {
    final result = _export([const AiSection('景點-東京', '📝 備註')]);
    expect(result.missing, isEmpty);
    expect(_segments(result.text).keys, ['section/景點-東京#📝 備註']);
  });

  test('待辦', () {
    final result = _export([const AiTodos()]);
    expect(_segments(result.text)['section/行程-東京春遊#✅ 待辦事項'], contains('辦護照'));
  });

  test('代購：行程筆記與獨立清單都有，委託人隱藏', () {
    final result = _export([const AiShopping()]);
    expect(
      _segments(result.text).keys,
      unorderedEquals([
        'section/行程-東京春遊#🛍️ 購物/代購事項',
        'section/代購清單#🛍️ 購物/代購事項',
      ]),
    );
    expect(result.text, isNot(contains('小明')));
    expect(result.clients, 5);
  });

  test('景點列表只供參考，不含座標', () {
    final result = _export([const AiPlaces()]);
    expect(_segments(result.text), isEmpty);
    final line = result.text
        .split('\n')
        .singleWhere((l) => l.startsWith('- 淺草寺'));
    expect(line, contains('🗺️ 周邊地點'));
    expect(line, contains('台東區淺草 2-3-1'));
    expect(line, contains('早上人少'));
    expect(line, contains('排在 3/12'));
    expect(result.text, isNot(contains('139.79')));
    expect(
      result.text.split('\n').singleWhere((l) => l.startsWith('- 示範飯店')),
      contains('已預約'),
    );
  });

  test('只列還沒排的景點', () {
    final result = _export([const AiPlaces(list: '景點-東京', unscheduled: true)]);
    expect(result.text, contains('- 上野公園'));
    expect(result.text, isNot(contains('- 淺草寺')));
  });

  test('單一景點與單一待選行程是完整原文', () {
    final result = _export([
      const AiPlace('景點-東京', '淺草寺'),
      const AiWish('谷根千散步'),
    ]);
    final segments = _segments(result.text);
    expect(segments['place/景點-東京#淺草寺'], contains('經緯度：35.7148000'));
    expect(
      segments['wish/谷根千散步'],
      _lf(File('$_dir/待選行程/谷根千散步.md').readAsStringSync()).trimRight(),
    );
  });

  test('待選行程列表', () {
    final result = _export([const AiWishlist()]);
    expect(_segments(result.text), isEmpty);
    expect(result.text, contains('谷根千散步'));
    expect(result.text, contains('川越'));
    expect(result.text, contains('根津神社'));
  });

  test('總覽：列出所有東西，每個代號都拿得到內容', () {
    final data = _vault();
    final text = _export([const AiIndex()], data: data).text;
    for (final expected in [
      'day=2027-03-12..2027-03-15（五–一）',
      'day=2027-03-16（二）',
      '航班資訊 k=',
      '- 景點-東京 k=',
      '8 個景點',
      '- 谷根千散步 k=',
      'todos',
    ]) {
      expect(text, contains(expected));
    }
    // 編碼過的中文名稱會讓總覽變很長
    expect(text, isNot(contains('%')));
    final codes = RegExp(
      r'k=([0-9a-f]{6})',
    ).allMatches(text).map((m) => m.group(1)!).toList();
    expect(codes.length, greaterThan(8));
    expect(codes.toSet().length, codes.length);
    for (final code in codes) {
      final result = _export([AiCode(code)], data: data);
      expect(result.missing, isEmpty, reason: code);
      expect(result.titles, isNotEmpty, reason: code);
    }
  });

  test('用代號要和用名稱要的內容相同', () {
    for (final request in const [
      AiSection('行程-東京春遊', '🛏️ 住宿'),
      AiPlaces(list: '景點-東京'),
      AiWish('谷根千散步'),
    ]) {
      expect(
        _export([AiCode(aiCodeOf(request))]).text,
        _export([request]).text,
      );
    }
    final list = aiCodeOf(const AiPlaces(list: '景點-東京'));
    expect(
      _export([AiCode(list, unscheduled: true)]).text,
      _export(const [AiPlaces(list: '景點-東京', unscheduled: true)]).text,
    );
  });

  test('檔名只有日期或固定的名稱', () {
    expect(aiFileName([_days(12)]), '蕉遊-3-12.md');
    expect(aiFileName([const AiTodos(), _days(12, 16)]), '蕉遊-3-12到3-16.md');
    expect(aiFileName(const [AiIndex()]), '蕉遊-旅途總覽.md');
    expect(aiFileName(const [AiGuideRequest()]), '蕉遊-給AI的規則.md');
    expect(aiFileName(const [AiWish('預約代碼：SECRET')]), '蕉遊-旅途資料.md');
  });

  test('沒有的代號列為找不到，請對方重新提供總覽', () {
    final result = _export(const [AiCode('000000')]);
    expect(result.missing.single, contains('000000'));
    expect(result.missing.single, contains('重新提供總覽'));
    expect(_segments(result.text), isEmpty);
  });

  test('總覽的日期：中斷的分開寫，跨月連續的併起來', () {
    final data = _vault({
      '行程-新.md': [
        '## 📋 行程概要',
        for (final d in ['2027/04/30（五）', '2027/05/01（六）', '2027/05/03（一）'])
          '\n### 📆 $d\n\n- 甲',
      ].join('\n'),
    });
    expect(
      _export([const AiIndex()], data: data).text,
      contains('- 行程-新｜day=2027-04-30..2027-05-01（五–六）、day=2027-05-03（一）'),
    );
  });

  test('代號剛好重複：總覽給完整連結，用代號要時不猜', () {
    final seen = <String, String>{};
    late List<String> pair;
    for (var i = 0; ; i++) {
      final other = seen[aiCodeOf(AiWish('甲$i'))];
      if (other != null) {
        pair = [other, '甲$i'];
        break;
      }
      seen[aiCodeOf(AiWish('甲$i'))] = '甲$i';
    }
    final data = _vault({
      for (final name in pair) '待選行程/$name.md': '- **散步**\n',
    });
    final text = _export([const AiIndex()], data: data).text;
    for (final name in pair) {
      expect(text, contains('[$name](${buildAiLink([AiWish(name)])})'));
    }
    final code = aiCodeOf(AiWish(pair.first));
    expect(text, isNot(contains(code)));
    expect(_export([AiCode(code)], data: data).missing, hasLength(1));
  });

  test('找不到的都列出來，不丟例外', () {
    final result = _export([
      const AiSection('行程-東京春遊', '沒有這區'),
      const AiSection('沒有這份', '✈️ 航班資訊'),
      const AiPlace('景點-東京', '沒有這個'),
      const AiPlaces(list: '沒有這份'),
      const AiWish('沒有這個'),
    ]);
    expect(result.missing, hasLength(5));
    expect('找不到'.allMatches(result.text), hasLength(5));
    expect(_segments(result.text), isEmpty);
  });

  test('同名而分不出來的不輸出', () {
    const place = '### 同名\n- 地址：甲\n\n';
    final result = _export(
      [const AiPlace('景點-重複', '同名'), const AiSection('行程-重複', '📎 備註')],
      data: _vault({
        '景點-重複.md': '## 🏨 住宿\n\n$place$place',
        '行程-重複.md':
            '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n- 甲\n\n## 📎 備註\n\n- 一\n\n## 📎 備註\n\n- 二\n',
      }),
    );
    expect(result.missing, hasLength(2));
    expect(_segments(result.text), isEmpty);
  });

  test('只寫檔名、省略資料夾也找得到；結尾多了標點也可以', () {
    final data = _vault({'旅途/景點-京都.md': '## 🏨 住宿\n\n### 京都旅館\n- 地址：京都\n'});
    final result = _export([
      const AiPlace('景點-京都', '京都旅館'),
      const AiPlace('景點-東京', '淺草寺)。'),
    ], data: data);
    expect(result.missing, isEmpty);
    expect(_segments(result.text).keys, [
      'place/旅途/景點-京都#京都旅館',
      'place/景點-東京#淺草寺',
    ]);
  });

  test('參考內容裡的代碼也隱藏', () {
    final data = _vault({
      '景點-代碼.md': '## 🏨 住宿\n\n### 某旅館\n- 地址：東京\n- 備註：預約代碼：SECRET9\n',
      '行程-代碼.md': '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n- [[景點-代碼#某旅館]]\n',
    });
    for (final request in [
      AiDays(DateTime(2027, 4, 1), DateTime(2027, 4, 1)),
      const AiPlaces(),
      const AiPlace('景點-代碼', '某旅館'),
    ]) {
      final result = _export([request], data: data);
      expect(result.text, contains('某旅館'));
      expect(result.text, isNot(contains('SECRET9')), reason: '$request');
      expect(result.bookingCodes, greaterThan(0));
    }
  });

  test('委託人名單與一般筆記不給', () {
    final data = _vault({
      '委託人.md': '## 名單\n\n- 小明：台北\n',
      '日記.md': '## 密碼\n\n- 1234\n',
    });
    final result = _export([
      const AiSection('委託人', '名單'),
      const AiSection('日記', '密碼'),
      const AiSection('代購清單', '🛍️ 購物/代購事項'),
    ], data: data);
    expect(result.missing, ['委託人#名單', '日記#密碼']);
    expect(result.text, isNot(contains('台北')));
    expect(result.text, isNot(contains('1234')));
    expect(_segments(result.text).keys, ['section/代購清單#🛍️ 購物/代購事項']);
  });

  test('列表與總覽裡的名稱、區域、點也隱藏代碼', () {
    final data = _vault({
      '待選行程/甲.md': '區域：訂房代碼：SECRET1\n\n- **訂房代碼：SECRET2**\n- **看海**\n',
      '待選行程/預約代碼：SECRET3.md': '- **散步**\n',
      '景點-代碼.md': '## 🏨 住宿\n\n### 旅館 預約代碼：SECRET4\n- 地址：東京\n',
    });
    for (final request in const [AiIndex(), AiWishlist(), AiPlaces()]) {
      final text = _export([request], data: data).text;
      expect(text, isNot(contains('SECRET')), reason: '$request');
    }
    // 代碼後面的其他欄位還在
    expect(_export(const [AiWishlist()], data: data).text, contains('看海'));
    expect(_export(const [AiPlaces()], data: data).text, contains('東京'));
  });

  test('CRLF 檔案輸出成 LF，版本碼相同', () {
    const content = '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n- 甲\n- 乙\n';
    final day = AiDays(DateTime(2027, 4, 1), DateTime(2027, 4, 1));
    final lf = _export([day], data: _vault({'行程-新.md': content}));
    final crlf = _export([
      day,
    ], data: _vault({'行程-新.md': content.replaceAll('\n', '\r\n')}));
    expect(crlf.text, lf.text);
    expect(crlf.text, isNot(contains('\r')));
  });

  test('筆記型別：獨立代購清單仍是一般筆記', () {
    expect(
      _vault().notes.singleWhere((n) => n.filePath == '代購清單.md'),
      isNot(isA<LocationNote>()),
    );
  });
}

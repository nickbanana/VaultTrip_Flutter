import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/ai/ai_apply.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_agent.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_reply.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

final _source = File(
  'assets/schemas/trip_schema_v1.yml',
).readAsStringSync().replaceAll('\r\n', '\n');

String _guide([String Function(String)? edit]) =>
    buildAiGuide(SchemaLoader().parse(edit?.call(_source) ?? _source));

void main() {
  test('簡短提醒的內容固定', () {
    expect(
      aiReminder(),
      '【蕉遊旅途資料】規則版本 6\n'
      '這次貼的是最新資料，取代先前貼過的；以最後貼的為準。\n'
      '要修改時：只回傳有改的段落，每段整段重寫，放在一個程式碼區塊裡，\n'
      '保留 @@蕉遊 開頭的行與〔已隱藏N〕，沒改的行照抄。\n'
      '需要更多資料：$aiLinkBase#index',
    );
  });

  test('內建 schema：2,500 字以內，該講的都有', () {
    final guide = _guide();
    expect(guide.length, lessThanOrEqualTo(2500));
    final schema = SchemaLoader().parse(_source);
    for (final text in [
      '規則版本 $aiGuideVersion',
      for (final s in schema.itinerary.sections) s.heading,
      '${schema.dayItem.expenses.keyword}：',
      ...schema.dayItem.expenses.categories,
      for (final param in [
        'index',
        'k=',
        'day=',
        'section=',
        'todos',
        'shopping',
        'stays',
        'places',
        'unscheduled',
        'place=',
        'wishlist',
        'wish=',
      ])
        param,
      '@@蕉遊 end',
      '〔已隱藏',
      ' new',
      '「出門：」',
      '### 📆 2027/02/20（六）',
    ]) {
      expect(guide, contains(text));
    }
  });

  test('範例網址都是有效的連結', () {
    final urls = RegExp(
      '${RegExp.escape(aiLinkBase)}#[^\\s`)]+',
    ).allMatches(_guide()).map((m) => m.group(0)!).toList();
    expect(urls, isNotEmpty);
    for (final url in urls) {
      expect(parseAiLink(Uri.parse(url))!.unknown, isEmpty, reason: url);
    }
  });

  test('新增景點與待選行程的範例，app 真的收', () {
    final guide = _guide();
    final segments = [
      for (final s in parseAiReply(guide))
        if (s.isNew) s,
    ];
    expect(
      segments.map((s) => s.target.runtimeType),
      containsAll([AiPlaceTarget, AiWishTarget]),
    );
    const list = '景點-東京.md';
    final content = File('docs/sample-trip/$list').readAsStringSync();
    final schema = SchemaLoader().parse(_source);
    final changes = reviewAiReply(
      AiVaultData(
        notes: [SchemaParser(schema).parse(filePath: list, content: content)],
        contents: {list: content},
        schema: schema,
        index: VaultLinkIndex(filePaths: const [list]),
      ),
      segments,
    );
    for (final c in changes) {
      expect((c.state, c.problem), (AiChangeState.ready, null));
      expect(c.warnings, isEmpty, reason: c.title);
      expect(c.notes, isEmpty);
    }
  });

  test('說明不能改的東西', () {
    for (final text in ['景點名稱', '座標', '地圖 ID', '不能放進網址', '別的段落']) {
      expect(_guide(), contains(text));
    }
  });

  test('改過標題的 schema，規則跟著變', () {
    final guide = _guide(
      (s) => s
          .replaceAll('🚇 交通安排', '🚌 怎麼移動')
          .replaceAll('### 📆 {年}/{月}/{日}（{星期幾}）', '### {年}.{月}.{日} {星期幾}'),
    );
    expect(guide, contains('🚌 怎麼移動'));
    expect(guide, isNot(contains('🚇 交通安排')));
    expect(guide, contains('### 2027.02.20 六'));
  });

  test('schema 沒有的區塊就不說明寫法', () {
    final guide = _guide(
      (s) => s
          .replaceAll(
            RegExp(r'      - heading: "✅ 待辦事項"\n        todos: true\n'),
            '',
          )
          .replaceAll(
            RegExp(r'      - heading: "🛏️ 住宿"\n        stays: true\n'),
            '',
          )
          .replaceAll(
            RegExp(r'      - heading: "🛍️ 購物/代購事項"\n        shopping: true\n'),
            '',
          ),
    );
    expect(guide, isNot(contains('「出門：」')));
    expect(guide, isNot(contains('⏰')));
    expect(guide, isNot(contains('取消期限')));
    expect(guide, isNot(contains('委託')));
  });

  test('依常用的 AI 換規則：Claude 與 ChatGPT 相同，Gemini 用程式碼區塊', () {
    final schema = SchemaLoader().parse(_source);
    final claude = buildAiGuide(schema);
    expect(buildAiGuide(schema, agent: AiAgent.chatgpt), claude);
    expect(claude, contains('不要放進程式碼區塊'));
    final gemini = buildAiGuide(schema, agent: AiAgent.gemini);
    expect(gemini, isNot(claude));
    expect(gemini, contains('分享到蕉遊'));
    expect(gemini, isNot(contains('不要放進程式碼區塊')));
    expect(gemini.length, lessThanOrEqualTo(2500));
  });

  test('Open WebUI：對話優先、再查知識庫，都沒有才要資料', () {
    final schema = SchemaLoader().parse(_source);
    final guide = buildAiGuide(schema, agent: AiAgent.openWebUi);
    int at(String text) {
      expect(guide, contains(text));
      return guide.indexOf(text);
    }

    expect(at('1. 對話裡貼的'), lessThan(at('2. 知識庫：')));
    expect(at('2. 知識庫：'), lessThan(at('3. 都沒有：')));
    expect(guide, contains('{{CURRENT_DATETIME}}（{{CURRENT_TIMEZONE}}）'));
    expect(at('1. 對話裡貼的'), lessThan(at('`00-知識庫索引.md`')));
    expect(guide, contains('不必確認是不是最新'));
    expect(guide, contains('超過 1 小時'));
    expect(guide, contains('只有要輸出修改、知識庫沒有、我說剛改過時，才請我提供。'));
    expect(guide, contains('不確定資料時間'));
    expect(guide, contains('狀態不明或還沒確認過'));
    expect(guide, contains('匯入失敗'));
    expect(guide, contains('以哪個為準？'));
    expect(guide, contains('以最後貼的為準'));
    expect(guide, isNot(contains('你看不到')));
    // 知識庫的原文沒有版本碼，不能直接拿來改
    expect(guide, contains('知識庫的原文沒有 `v=`'));
    // 連結可以直接點，寫法同 ChatGPT
    expect(guide, contains('不要放進程式碼區塊'));
    // 規則只多了知識庫的說明，其他 AI 不提
    for (final agent in AiAgent.values) {
      expect(
        buildAiGuide(schema, agent: agent).contains('知識庫'),
        agent == AiAgent.openWebUi,
      );
      expect(
        buildAiGuide(schema, agent: agent).contains('CURRENT_DATETIME'),
        agent == AiAgent.openWebUi,
      );
    }
    expect(
      aiReminder(agent: AiAgent.openWebUi),
      contains('取代先前貼過的和知識庫裡的；以最後貼的為準'),
    );
    expect(guide.length, lessThanOrEqualTo(3100));
  });
}

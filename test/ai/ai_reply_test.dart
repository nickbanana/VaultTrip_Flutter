import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_reply.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';

String _fixture(String name) =>
    File('test/fixtures/ai_replies/$name.md').readAsStringSync();

AiReplySegment _one(String text) => parseAiReply(text).single;

void main() {
  group('已移除清單的名稱', () {
    String seg(String name, String body) =>
        '@@蕉遊 $name v=00000000\n$body\n@@蕉遊 end\n';
    List<(String, String?)> labels(String text) => [
      for (final l in aiSegmentLabels(parseAiReplyParts(text)))
        (l.title, l.detail),
    ];

    test('名稱都不同就不附說明', () {
      expect(
        labels(seg('day/2027-03-12', '- 甲') + seg('section/行程#✅ 待辦', '- 乙')),
        [('3/12（五）', null), ('✅ 待辦', null)],
      );
    });

    test('同一天的兩個版本：附第一個不同的地方；一模一樣的附第幾個', () {
      expect(
        labels(
          seg('day/2027-03-12', '### 標題\n- 10:00 甲') +
              seg('day/2027-03-12', '### 標題\n- 11:00 甲'),
        ),
        [('3/12（五）', '- 10:00 甲'), ('3/12（五）', '- 11:00 甲')],
      );
      expect(labels(seg('wish/川越', '- 甲') * 2), [
        ('川越', '第 1 個'),
        ('川越', '第 2 個'),
      ]);
    });

    test('不同筆記的同名區塊附筆記名稱；代碼不顯示', () {
      expect(
        labels(seg('section/一#🏨 住宿', '- 甲') + seg('section/二#🏨 住宿', '- 甲')),
        [('🏨 住宿', '一'), ('🏨 住宿', '二')],
      );
      final hidden = labels(
        seg('section/一#🏨 住宿', '- 訂房代碼：ABC123') +
            seg('section/一#🏨 住宿', '- 訂房代碼：XYZ789'),
      );
      expect('$hidden', isNot(contains('ABC123')));
      expect('$hidden', isNot(contains('XYZ789')));
    });
  });

  test('真實回覆：兩段，前後有說明', () {
    final segments = parseAiReply(_fixture('淺草寺延後'));
    expect(segments.map((s) => s.name), [
      'day/2027-03-12',
      'section/行程-東京春遊#✅ 待辦事項',
    ]);
    expect(segments.map((s) => s.version), ['feb795ac', '784f987f']);
    expect(segments.every((s) => s.problem == null && !s.isNew), isTrue);
    expect(segments.first.body, startsWith('### 📆 2027/03/12（五）\n\n- 08:30'));
    expect(segments.first.body, endsWith('「全日」區）'));
    expect(segments.last.body, endsWith('🛫 2027-03-16'));
  });

  test('真實回覆：隱藏代號原樣保留', () {
    final segment = _one(_fixture('住宿取消期限'));
    expect(segment.target, isA<AiSectionTarget>());
    expect(segment.body, contains('訂房代碼：〔已隱藏1〕'));
  });

  test('各種段落名稱', () {
    AiTarget? target(String name) =>
        _one('@@蕉遊 $name v=00000000\n- 甲\n@@蕉遊 end').target;

    expect(
      (target('day/2027-02-20')! as AiDayTarget).date,
      DateTime(2027, 2, 20),
    );
    final section = target('section/旅途/行程-東京#🛍️ 購物/代購事項')! as AiSectionTarget;
    expect((section.note, section.heading), ('旅途/行程-東京', '🛍️ 購物/代購事項'));
    final place = target('place/景點-東京#A #1 店')! as AiPlaceTarget;
    expect((place.list, place.name), ('景點-東京', 'A #1 店'));
    expect((target('wish/谷根千 散步')! as AiWishTarget).name, '谷根千 散步');
  });

  for (final name in [
    'day/2027-02-30',
    'day/明天',
    'foo/x',
    'section/只有筆記',
    'x',
  ]) {
    test('看不懂的段落名稱：$name', () {
      final segment = _one('@@蕉遊 $name v=00000000\n- 甲\n@@蕉遊 end');
      expect(segment.target, isNull);
      expect(segment.problem, isNotNull);
    });
  }

  test('new、沒寫版本、版本寫壞', () {
    final added = _one('@@蕉遊 day/2027-02-23 new\n- 甲\n@@蕉遊 end');
    expect((added.isNew, added.version), (true, null));
    expect(added.name, 'day/2027-02-23');
    final missing = _one('@@蕉遊 day/2027-02-23\n- 甲\n@@蕉遊 end');
    expect((missing.isNew, missing.version), (false, null));
    final broken = _one('@@蕉遊 day/2027-02-23 v=xyz\n- 甲\n@@蕉遊 end');
    expect((broken.isNew, broken.version), (false, null));
    expect(broken.target, isA<AiDayTarget>());
    // 照抄範例的「v=new」也算新增
    expect(_one('@@蕉遊 day/2027-02-23 v=new\n- 甲\n@@蕉遊 end').isNew, isTrue);
  });

  test('CRLF、標記行前後的空白', () {
    final segment = _one(
      '  @@蕉遊 day/2027-02-20 v=0000000a  \r\n\r\n- 甲\r\n  - 乙\r\n\r\n @@蕉遊 end \r\n',
    );
    expect(segment.version, '0000000a');
    expect(segment.body, '- 甲\n  - 乙');
    expect(segment.problem, isNull);
  });

  test('程式碼區塊的框線不留在內容裡，內容自己的保留', () {
    final segments = parseAiReply(
      '```markdown\n@@蕉遊 day/2027-02-20 v=00000000\n- 甲\n@@蕉遊 end\n```\n'
      '第二段：\n'
      '@@蕉遊 day/2027-02-21 v=00000000\n```\n- 乙\n```\n@@蕉遊 end\n'
      '@@蕉遊 wish/丙 v=00000000\n說明\n```\ncode\n```\n結尾\n@@蕉遊 end',
    );
    expect(segments.map((s) => s.body), [
      '- 甲',
      '- 乙',
      '說明\n```\ncode\n```\n結尾',
    ]);
  });

  test('單獨的 CR 也當作換行，不能夾帶標題', () {
    expect(
      _one('@@蕉遊 day/2027-02-20 v=00000000\n甲\r## 亂入\n@@蕉遊 end').body,
      '甲\n## 亂入',
    );
  });

  test('缺 end、沒結束就遇到下一段：內容不完整', () {
    final segments = parseAiReply(
      '@@蕉遊 day/2027-02-20 v=00000000\n- 甲\n'
      '@@蕉遊 day/2027-02-21 v=00000000\n- 乙\n@@蕉遊 end\n'
      '@@蕉遊 day/2027-02-22 v=00000000\n- 丙\n',
    );
    expect(segments.map((s) => s.problem != null), [true, false, true]);
    expect(segments.first.problem, contains('不完整'));
  });

  test('同一段出現兩次：都不能用', () {
    const one = '@@蕉遊 day/2027-02-20 v=00000000\n- 甲\n@@蕉遊 end\n';
    final segments = parseAiReply('$one$one');
    expect(segments, hasLength(2));
    expect(segments.every((s) => s.problem!.contains('重複')), isTrue);
  });

  test('判斷是不是 AI 的回覆', () {
    expect(hasAiReply(_fixture('住宿取消期限')), isTrue);
    for (final text in [
      '',
      '好吃的店\nhttps://maps.app.goo.gl/abc',
      aiReminder(),
      wrapReference('景點', '- 淺草寺'),
      '@@蕉遊 end',
      '請保留 @@蕉遊 day/2027-02-20 v=00000000 這行',
    ]) {
      expect(hasAiReply(text), isFalse, reason: text);
      expect(parseAiReply(text), isEmpty, reason: text);
    }
  });

  test('app 給 AI 的整份輸出貼回來也讀得懂，參考內容不算', () {
    final text = [
      aiReminder(),
      '筆記：行程',
      wrapSegment(target: 'day/2027-02-20', raw: '- 甲', shown: '- 甲'),
      wrapReference('景點', '- 淺草寺'),
    ].join('\n\n');
    expect(hasAiReply(text), isTrue);
    expect(_one(text).body, '- 甲');
  });
}

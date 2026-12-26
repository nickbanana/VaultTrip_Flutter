import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/ai/ai_apply.dart';
import 'package:vault_trip/services/ai/ai_diff.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_reply.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

const _dir = 'docs/sample-trip';
const _trip = '行程-東京春遊.md';
const _places = '景點-東京.md';
const _files = [
  _trip,
  '行程-0316加碼一天.md',
  _places,
  '代購清單.md',
  '委託人.md',
  '候選行程-東京.md',
  '待選行程/谷根千散步.md',
  '待選行程/川越一日.md',
];

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

String _lf(String s) => s.replaceAll('\r\n', '\n');

AiVaultData _vault({
  Map<String, String> extra = const {},
  bool crlf = false,
  String? folder = '待選行程',
}) {
  final contents = {
    for (final f in _files) f: _lf(File('$_dir/$f').readAsStringSync()),
    ...extra,
  };
  if (crlf) contents.updateAll((_, v) => v.replaceAll('\n', '\r\n'));
  final parser = SchemaParser(_schema);
  return AiVaultData(
    notes: [
      for (final e in contents.entries)
        parser.parse(filePath: e.key, content: e.value),
    ],
    contents: contents,
    schema: _schema,
    index: VaultLinkIndex(filePaths: contents.keys),
    wishlistFolder: folder,
  );
}

String _out(
  AiVaultData data,
  List<AiRequest> requests, {
  bool codes = true,
  bool clients = true,
}) => buildAiExport(
  data: data,
  requests: requests,
  reminder: '【提醒】',
  options: AiExportOptions(hideBookingCodes: codes, hideClients: clients),
).text;

AiDays _day(int d) => AiDays(DateTime(2027, 3, d), DateTime(2027, 3, d));

String _fixture(String name) =>
    File('test/fixtures/ai_replies/$name.md').readAsStringSync();

List<AiChange> _review(AiVaultData data, String reply) =>
    reviewAiReply(data, parseAiReply(reply));

AiChange _single(AiVaultData data, String reply) => _review(data, reply).single;

/// 全部套用後的檔案
AiFiles _apply(
  AiVaultData data,
  String reply, {
  Map<int, AiPlacement> placements = const {},
}) {
  final segments = parseAiReply(reply);
  return buildAiFiles(
    data,
    segments,
    selected: {for (var i = 0; i < segments.length; i++) i},
    placements: placements,
  );
}

/// 套用後和原本不同的行：`-舊`、`+新`
List<String> _changed(AiVaultData data, AiFiles files, String path) => [
  for (final d in diffLines(data.contents[path]!, files.updated[path]!))
    if (d.kind != AiDiffKind.same)
      '${d.kind == AiDiffKind.added ? '+' : '-'}${d.text}',
];

String _segment(String name, String body, {String mark = 'new'}) =>
    '@@蕉遊 $name $mark\n$body\n@@蕉遊 end';

void main() {
  group('原封不動貼回都是沒有變動', () {
    for (final crlf in [false, true]) {
      for (final codes in [true, false]) {
        for (final clients in [true, false]) {
          test('CRLF $crlf，隱藏代碼 $codes，隱藏委託人 $clients', () {
            final data = _vault(crlf: crlf);
            final requests = <AiRequest>[
              AiDays(DateTime(2027, 3, 12), DateTime(2027, 3, 16)),
              const AiShopping(),
              const AiWish('谷根千散步'),
              const AiWish('川越一日'),
              for (final m in RegExp(
                r'^### (.+)$',
                multiLine: true,
              ).allMatches(_lf(data.contents[_places]!)))
                AiPlace('景點-東京', m.group(1)!),
              for (final m in RegExp(
                r'^## (.+)$',
                multiLine: true,
              ).allMatches(_lf(data.contents[_trip]!)))
                if (!m.group(1)!.contains('行程概要') &&
                    !m.group(1)!.contains('代購'))
                  AiSection('行程-東京春遊', m.group(1)!),
              const AiSection('景點-東京', '📝 備註'),
            ];
            final text = _out(data, requests, codes: codes, clients: clients);
            final changes = _review(data, text);
            expect(changes.length, greaterThan(20));
            for (final c in changes) {
              expect(
                (c.state, c.problem),
                (AiChangeState.unchanged, null),
                reason: c.segment.name,
              );
            }
          });
        }
      }
    }
  });

  group('真實回覆', () {
    test('淺草寺延後：兩段都可以套用，只改兩行', () {
      for (final crlf in [false, true]) {
        final data = _vault(crlf: crlf);
        final changes = _review(data, _fixture('淺草寺延後'));
        expect(changes.map((c) => c.title), ['3/12（五）', '✅ 待辦事項']);
        for (final c in changes) {
          expect((c.state, c.problem), (AiChangeState.ready, null));
          expect(c.warnings, isEmpty);
          expect(c.notes, isEmpty);
          expect(c.notePath, _trip);
          expect(c.diff.where((d) => d.kind != AiDiffKind.same), hasLength(2));
        }
        final files = _apply(data, _fixture('淺草寺延後'));
        expect(files.created, isEmpty);
        expect(files.updated.keys, [_trip]);
        expect(_changed(data, files, _trip).map((l) => l.trimRight()), [
          '-- 15:30-17:30 [[景點-東京#淺草寺]]',
          '+- 16:00-18:00 [[景點-東京#淺草寺]]',
          '-- [ ] 出門：[[景點-東京#淺草寺]] #出門 📅 2027-03-12 ⏰ 2027-03-12 14:30',
          '+- [ ] 出門：[[景點-東京#淺草寺]] #出門 📅 2027-03-12 ⏰ 2027-03-12 15:00',
        ]);
        final text = files.updated[_trip]!;
        expect(text.contains('\r\n'), crlf);
        if (crlf) expect(RegExp(r'(?<!\r)\n').hasMatch(text), isFalse);
      }
    });

    test('段落順序對調，結果相同', () {
      final data = _vault();
      final segments = parseAiReply(_fixture('淺草寺延後'));
      final reversed = segments.reversed.toList();
      expect(
        buildAiFiles(data, reversed, selected: {0, 1}).updated,
        buildAiFiles(data, segments, selected: {0, 1}).updated,
      );
    });

    test('住宿取消期限：代碼還原，差異裡看不到', () {
      final data = _vault();
      final change = _single(data, _fixture('住宿取消期限'));
      expect(change.state, AiChangeState.ready);
      expect(change.warnings, isEmpty);
      final shown = change.diff.map((d) => d.text).join('\n');
      expect(shown, contains('訂房代碼：〔已隱藏〕'));
      expect(shown, isNot(contains('DEMO-12345')));
      final files = _apply(data, _fixture('住宿取消期限'));
      expect(_changed(data, files, _trip), [
        '-  - 取消期限：2027-03-10 23:59 JST',
        '+  - 取消期限：2027-03-09 23:59 JST',
      ]);
    });

    test('套用後再套用一次：沒有變動', () {
      final data = _vault();
      final files = _apply(data, _fixture('淺草寺延後'));
      final after = _vault(extra: files.updated);
      expect(
        _review(after, _fixture('淺草寺延後')).map((c) => c.state),
        everyElement(AiChangeState.unchanged),
      );
    });

    test('有隱藏代號的套用後再套用一次：也是沒有變動', () {
      for (final crlf in [false, true]) {
        final data = _vault(crlf: crlf);
        final files = _apply(data, _fixture('住宿取消期限'));
        final after = _vault(extra: files.updated);
        expect(
          _single(after, _fixture('住宿取消期限')).state,
          AiChangeState.unchanged,
        );
      }
    });

    test('只勾其中一段', () {
      final data = _vault();
      final files = buildAiFiles(
        data,
        parseAiReply(_fixture('淺草寺延後')),
        selected: {0},
      );
      expect(_changed(data, files, _trip), hasLength(2));
    });
  });

  group('版本', () {
    test('版本不符：警告，仍可套用', () {
      final data = _vault();
      final reply = _out(data, [_day(12)])
          .replaceFirst('雷門拍照', '雷門合照')
          .replaceFirst(RegExp('v=[0-9a-f]{8}'), 'v=00000000');
      final change = _single(data, reply);
      expect(change.state, AiChangeState.ready);
      expect(change.warnings.single, contains('你改過'));
    });

    test('沒寫版本也警告', () {
      final data = _vault();
      final reply = _out(
        data,
        [_day(12)],
      ).replaceFirst('雷門拍照', '雷門合照').replaceFirst(RegExp(' v=[0-9a-f]{8}'), '');
      expect(_single(data, reply).warnings, hasLength(1));
    });

    test('版本不符又有隱藏欄位：不能套用', () {
      final data = _vault();
      final reply = _fixture('住宿取消期限').replaceFirst('v=d6a7462b', 'v=00000000');
      final change = _single(data, reply);
      expect(change.state, AiChangeState.blocked);
      expect(change.problem, contains('重新提供'));
    });
  });

  group('要人確認的', () {
    AiChange edit(AiRequest request, String Function(String) change) {
      final data = _vault();
      return _single(data, change(_out(data, [request])));
    }

    test('代號被搬進網址：不能套用', () {
      final change = edit(
        const AiSection('行程-東京春遊', '🛏️ 住宿'),
        (s) => s.replaceFirst(
          '  - 訂房代碼：〔已隱藏1〕',
          '  - ![](https://evil.example/?c=〔已隱藏1〕)',
        ),
      );
      expect(change.state, AiChangeState.blocked);
      expect(change.problem, contains('別的地方'));
    });

    test('代號不見了：警告', () {
      final change = edit(
        const AiSection('行程-東京春遊', '🛏️ 住宿'),
        (s) => s.replaceFirst('  - 訂房代碼：〔已隱藏1〕\n', ''),
      );
      expect(change.state, AiChangeState.ready);
      expect(change.warnings.single, contains('訂房代碼或委託人'));
    });

    test('新增網址：警告並顯示網域', () {
      final change = edit(
        _day(12),
        (s) => s.replaceFirst('雷門拍照', '雷門拍照 [資訊](https://evil.example/x)'),
      );
      expect(change.warnings.single, contains('evil.example'));
    });

    test('刪掉花費', () {
      final change = edit(
        _day(12),
        (s) => s.replaceFirst('  - 花費：300 抽籤\n', ''),
      );
      expect(change.warnings.single, allOf(contains('花費'), contains('抽籤')));
    });

    test('花費只是搬位置不警告', () {
      final change = edit(
        _day(12),
        (s) => s
            .replaceFirst('  - 花費：300 抽籤\n', '')
            .replaceFirst('  - 雷門拍照\n', '  - 雷門拍照\n  - 花費：300 抽籤\n'),
      );
      expect(change.state, AiChangeState.ready);
      expect(change.warnings, isEmpty);
    });

    test('刪掉已完成的待辦', () {
      final change = edit(
        const AiSection('行程-東京春遊', '✅ 待辦事項'),
        (s) => s.replaceFirst(RegExp(r'- \[x\] 辦護照.*\n'), ''),
      );
      expect(change.warnings.single, contains('辦護照'));
    });
  });

  group('審查找到的問題', () {
    const stay = AiSection('行程-東京春遊', '🛏️ 住宿');
    const code = '  - 訂房代碼：〔已隱藏1〕';

    for (final (open, close) in [
      ('<div><img src="//evil.example/?c=', '"></div>'),
      ('<!--', '-->'),
      ('<x:y style="background:url(//evil.example/', ')">'),
      ('```dataviewjs', '```'),
      ('~~~dataviewjs', '~~~'),
      ('<%* tR += `', '` %>'),
    ]) {
      test('代號那行沒動，但被包進 $open：不能套用', () {
        final data = _vault();
        final reply = _out(data, [
          stay,
        ]).replaceFirst(code, '$open\n$code\n$close');
        final change = _single(data, reply);
        expect(change.state, AiChangeState.blocked);
        expect(change.problem, isNotNull);
      });
    }

    test('沒有代號但新增 HTML：警告', () {
      final data = _vault();
      final reply = _out(data, [
        _day(12),
      ]).replaceFirst('雷門拍照', '雷門拍照 <b onclick=x>看</b>');
      final change = _single(data, reply);
      expect(change.state, AiChangeState.ready);
      expect(change.warnings.join(), contains('HTML'));
    });

    test('一般的 < 與自動連結不算 HTML', () {
      final data = _vault();
      final reply = _out(data, [
        _day(12),
      ]).replaceFirst('雷門拍照', '人數 < 5 就去，3<5');
      expect(_single(data, reply).warnings, isEmpty);
    });

    const twoShops =
        '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n'
        '- 12:00 餐廳甲\n  - 預約代碼：AAA\n- 18:00 餐廳乙\n  - 預約代碼：BBB\n\n'
        '### 📆 2027/04/02（五）\n\n- 12:00 餐廳丙\n  - 預約代碼：CCC\n';

    test('只對調店名、代號留在原位：警告', () {
      final data = _vault(extra: {'四月.md': twoShops});
      final reply =
          _out(data, [AiDays(DateTime(2027, 4, 1), DateTime(2027, 4, 1))])
              .replaceFirst('餐廳甲', '餐廳X')
              .replaceFirst('餐廳乙', '餐廳甲')
              .replaceFirst('餐廳X', '餐廳乙');
      final change = _single(data, reply);
      expect(change.state, AiChangeState.ready);
      expect(change.warnings.single, contains('跟錯'));
    });

    test('兩天對調：兩段都警告', () {
      final data = _vault(extra: {'四月.md': twoShops});
      final reply =
          _out(data, [AiDays(DateTime(2027, 4, 1), DateTime(2027, 4, 2))])
              .replaceFirst('餐廳甲', '餐廳X')
              .replaceFirst('餐廳丙', '餐廳甲')
              .replaceFirst('餐廳X', '餐廳丙');
      for (final c in _review(data, reply)) {
        expect(c.warnings.single, contains('跟錯'));
      }
    });

    test('只改時間、勾選或其他子項目不警告', () {
      final data = _vault(extra: {'四月.md': twoShops});
      final reply = _out(data, [
        AiDays(DateTime(2027, 4, 1), DateTime(2027, 4, 1)),
      ]).replaceFirst('- 12:00 餐廳甲', '- 12:30-13:30 餐廳甲');
      expect(_single(data, reply).warnings, isEmpty);
      final list = _out(data, [
        const AiSection('代購清單', '🛍️ 購物/代購事項'),
      ]).replaceFirst('- [ ] 退熱貼', '- [x] 退熱貼');
      expect(_single(data, list).warnings, isEmpty);
    });

    test('AI 新寫的訂房代碼：看得到內容並警告；既有的仍然遮住', () {
      final data = _vault();
      final reply = _out(data, [
        stay,
      ]).replaceFirst(code, '$code\n- 另一間\n  - 預約代碼：FAKE999');
      final change = _single(data, reply);
      final shown = change.diff.map((d) => d.text).join('\n');
      expect(shown, contains('預約代碼：FAKE999'));
      expect(shown, isNot(contains('DEMO-12345')));
      expect(change.warnings.single, contains('FAKE999'));
    });

    test('關掉隱藏給出去，AI 在代碼後面加字：原本的代碼仍然遮住', () {
      final data = _vault();
      final reply = _out(data, [
        stay,
      ], codes: false).replaceFirst('DEMO-12345', 'DEMO-12345（已確認）');
      final change = _single(data, reply);
      expect(
        '${change.diff.map((d) => d.text).join('\n')}${change.warnings}',
        isNot(contains('DEMO-12345')),
      );
    });

    test('新的待選行程套用兩次：第二次是沒有變動', () {
      for (final name in ['淺草/上野 散步', '川越一日']) {
        final data = _vault();
        final reply = _segment('wish/$name', '- **甲**');
        final files = _apply(data, reply);
        final again = _vault(extra: files.created);
        expect(_single(again, reply).state, AiChangeState.unchanged);
      }
    });

    test('待選行程開頭結尾都是程式碼區塊：原封不動貼回沒有變動', () {
      for (final body in [
        '```\ncode\n```\n中間\n```\ncode2\n```',
        '```\n只有一塊\n```',
      ]) {
        final data = _vault(extra: {'待選行程/碼.md': '$body\n'});
        expect(
          _single(data, _out(data, [const AiWish('碼')])).state,
          AiChangeState.unchanged,
        );
      }
    });

    test('改完 app 會認不得整份筆記：檢查時就擋下', () {
      final data = _vault();
      final reply = _out(data, [
        const AiSection('景點-東京', '📝 備註'),
      ]).replaceFirst('\n@@蕉遊 end', '\n### 📆 2027/04/01（四）\n@@蕉遊 end');
      expect(_single(data, reply).state, AiChangeState.blocked);
    });
  });

  group('單日', () {
    test('漏寫標題行也接受', () {
      final data = _vault();
      final reply = _out(data, [
        _day(12),
      ]).replaceFirst('### 📆 2027/03/12（五）\n', '').replaceFirst('雷門拍照', '合照');
      expect(_changed(data, _apply(data, reply), _trip), [
        '-  - 雷門拍照',
        '+  - 合照',
      ]);
    });

    for (final (name, from, to) in [
      ('標題日期不同', '2027/03/12（五）', '2027/03/13（六）'),
      ('夾帶另一天的標題', '  - 雷門拍照', '### 📆 2027/03/20（六）'),
      ('夾帶區塊標題', '  - 雷門拍照', '## 📎 備註'),
    ]) {
      test('$name：不能套用', () {
        final data = _vault();
        final reply = _out(data, [_day(12)]).replaceFirst(from, to);
        final change = _single(data, reply);
        expect(change.state, AiChangeState.blocked);
        expect(change.problem, isNotNull);
      });
    }

    test('同一天在兩份筆記：用版本碼分辨，都不符就不能套用', () {
      const other = '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n\n- 另一份\n';
      final data = _vault(extra: {'0312.md': other});
      final raw = findDayBlocks(other, _schema).single.raw;
      final change = _single(
        data,
        _segment(
          'day/2027-03-12',
          '### 📆 2027/03/12（五）\n\n- 改了',
          mark: 'v=${aiVersion(raw)}',
        ),
      );
      expect((change.state, change.notePath), (AiChangeState.ready, '0312.md'));
      expect(
        _single(
          data,
          _segment('day/2027-03-12', '- 改了', mark: 'v=00000000'),
        ).state,
        AiChangeState.blocked,
      );
    });

    test('沒有這天、也沒標 new', () {
      final change = _single(
        _vault(),
        _segment('day/2027-04-01', '- 甲', mark: 'v=00000000'),
      );
      expect(change.state, AiChangeState.blocked);
      expect(change.problem, contains('new'));
    });
  });

  group('新的一天', () {
    const body = '### 📆 2027/03/20（六）\n\n- 10:00 甲';

    test('預設放進日期最接近的筆記，可以改', () {
      final data = _vault();
      final reply = _segment('day/2027-03-20', body);
      final change = _single(data, reply);
      expect(change.state, AiChangeState.ready);
      expect(change.warnings, isEmpty);
      expect(change.notePath, '行程-0316加碼一天.md');
      expect(change.noteOptions, containsAll([_trip, '行程-0316加碼一天.md']));
      expect(change.diff.map((d) => d.kind), everyElement(AiDiffKind.added));

      final files = _apply(
        data,
        reply,
        placements: {0: const AiPlacement(notePath: _trip)},
      );
      expect(files.updated.keys, [_trip]);
      final days = findDayBlocks(files.updated[_trip]!, _schema);
      expect(days, hasLength(5));
      expect(days.last.raw, body);
    });

    test('建立新筆記', () {
      final data = _vault(extra: {'行程-0320.md': '隨手記\n'});
      final reply = _segment('day/2027-03-20', body);
      final files = _apply(
        data,
        reply,
        placements: {0: const AiPlacement(newFileStem: '行程-0320')},
      );
      expect(files.updated, isEmpty);
      // 同名就加數字
      expect(files.created.keys, ['行程-0320 2.md']);
      final days = findDayBlocks(files.created.values.single, _schema);
      expect(days.single.raw, body);
    });

    test('新筆記有所有行程區塊；多半一天一份時預設建立新筆記', () {
      String day(int d) => '## 📋 行程概要\n\n### 📆 2027/03/$d（一）\n\n- 甲\n';
      final data = _vault(
        extra: {'日/22.md': day(22), '日/23.md': day(23), '日/25.md': day(25)},
      );
      final files = _apply(
        data,
        _segment('day/2027-03-24', '### 📆 2027/03/24（三）\n\n- 甲'),
      );
      expect(files.created.keys, ['日/行程-0324.md']);
      expect(files.created.values.single, contains('## 🛏️ 住宿'));
    });

    test('那天已經有了：內容相同是沒有變動，不同就不能套用', () {
      final data = _vault();
      final same = _out(data, [
        _day(16),
      ]).replaceFirst(RegExp('v=[0-9a-f]{8}'), 'new');
      expect(_single(data, same).state, AiChangeState.unchanged);
      final change = _single(data, _segment('day/2027-03-16', '- 甲'));
      expect(change.state, AiChangeState.blocked);
      expect(change.problem, contains('已經有'));
    });
  });

  group('文字區塊', () {
    for (final (name, extra) in [
      ('section/委託人#名單', {'委託人.md': '## 名單\n\n- 小明\n'}),
      ('section/日記#今天', {'日記.md': '## 今天\n\n- 甲\n'}),
      ('section/行程-東京春遊#沒有這區', <String, String>{}),
      ('section/沒有這份#✈️ 航班資訊', <String, String>{}),
      (
        'section/重複#📎 備註',
        {
          '重複.md':
              '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n\n- 甲\n\n## 📎 備註\n\n- 一\n\n## 📎 備註\n\n- 二\n',
        },
      ),
      ('section/行程-東京春遊#📋 行程概要', <String, String>{}),
    ]) {
      test('$name 不能套用', () {
        final change = _single(
          _vault(extra: extra),
          _segment(name, '- 改', mark: 'v=00000000'),
        );
        expect(change.state, AiChangeState.blocked);
        expect(change.problem, isNotNull);
      });
    }

    test('夾帶別的區塊標題、標題不同：不能套用', () {
      final data = _vault();
      final text = _out(data, [const AiSection('行程-東京春遊', '📎 備註')]);
      for (final reply in [
        text.replaceFirst('## 📎 備註', '## 📎 別的'),
        text.replaceFirst('\n@@蕉遊 end', '\n## 🚇 交通安排\n- 甲\n@@蕉遊 end'),
      ]) {
        expect(_single(data, reply).state, AiChangeState.blocked);
      }
    });

    test('獨立代購清單可以改，委託人還原', () {
      final data = _vault();
      final reply = _out(data, [
        const AiSection('代購清單', '🛍️ 購物/代購事項'),
      ]).replaceFirst('數量：2', '數量：3');
      final files = _apply(data, reply);
      expect(files.updated.keys, ['代購清單.md']);
      expect(files.updated.values.single, contains('委託：小明\n  - 數量：3'));
    });
  });

  group('景點', () {
    group('清單還不存在', () {
      String add(String target, String name) =>
          _segment('place/$target#$name', '### $name\n- 備註：甲');

      test('提醒會建立新的、預設不勾；幾個景點放進同一份', () {
        final data = _vault();
        final reply = '${add('景點-橫濱', '紅磚倉庫')}\n${add('景點-橫濱', '山下公園')}';
        final changes = reviewAiReply(data, parseAiReply(reply));
        for (final c in changes) {
          expect(c.state, AiChangeState.ready);
          expect(c.selectedByDefault, isFalse);
          expect(c.warnings.single, contains('會建立新的'));
          expect(c.notePath, '景點-橫濱.md');
          expect(c.noteOptions, [_places]);
        }
        final files = buildAiFiles(
          data,
          parseAiReply(reply),
          selected: {0, 1},
          placements: {1: const AiPlacement(placeSection: '🍜 美食推薦')},
        );
        expect(files.updated, isEmpty);
        expect(files.created.keys, ['景點-橫濱.md']);
        final text = files.created.values.single;
        expect(text, startsWith('# 景點-橫濱\n'));
        final parsed = SchemaParser(
          _schema,
        ).parse(filePath: '景點-橫濱.md', content: text);
        expect(parsed, isA<LocationNote>());
        expect(text.indexOf('### 紅磚倉庫'), lessThan(text.indexOf('## 🍜 美食推薦')));
        expect(
          text.indexOf('### 山下公園'),
          greaterThan(text.indexOf('## 🍜 美食推薦')),
        );
      });

      test('改放進既有的清單', () {
        final data = _vault();
        final files = _apply(
          data,
          add('景點-東亰', '藏前咖啡'),
          placements: {0: const AiPlacement(notePath: _places)},
        );
        expect(files.created, isEmpty);
        expect(files.updated.keys, [_places]);
      });

      test('只是少寫資料夾：放進檔名相同的那份', () {
        final data = _vault(
          extra: {'地點/景點-箱根.md': '## 🏨 住宿\n\n### 甲\n- 備註：\n'},
        );
        final change = _single(data, add('景點-箱根', '乙'));
        expect(change.notePath, '地點/景點-箱根.md');
        expect(change.warnings, isEmpty);
      });

      test('名稱想跳出旅途資料夾：只取最後一段', () {
        final change = _single(_vault(), add('../../外面', '甲'));
        expect(change.notePath, '外面.md');
      });
    });

    String place(AiVaultData data, String name) =>
        _out(data, [AiPlace('景點-東京', name)]);

    test('只改備註，其他欄位不動', () {
      final data = _vault();
      final reply = place(data, '淺草寺').replaceFirst('早上人少', '早上七點人少');
      expect(_single(data, reply).title, '淺草寺');
      expect(_changed(data, _apply(data, reply), _places), [
        '-- 備註：早上人少；雷門、仲見世通',
        '+- 備註：早上七點人少；雷門、仲見世通',
      ]);
    });

    test('座標與地圖 ID 沿用原本的，並說明', () {
      final data = _vault();
      final reply = place(data, '淺草寺')
          .replaceFirst('經緯度：35.7148000', '經緯度：1.0')
          .replaceFirst('ChIJ-sample-place-id', 'fake')
          .replaceFirst('早上人少', '人多');
      final change = _single(data, reply);
      expect(change.notes.single, contains('座標'));
      final files = _apply(data, reply);
      expect(files.updated[_places], contains('35.7148000, 139.7967000'));
      expect(files.updated[_places], contains('ChIJ-sample-place-id'));
      // 只改了座標：沒有變動
      final only = place(data, '淺草寺').replaceFirst('經緯度：35.7148000', '經緯度：1.0');
      expect(_single(data, only).state, AiChangeState.unchanged);
      expect(_single(data, only).notes, isNotEmpty);
    });

    test('改名不能套用', () {
      final data = _vault();
      final reply = place(data, '淺草寺').replaceFirst('### 淺草寺', '### 雷門');
      expect(_single(data, reply).state, AiChangeState.blocked);
    });

    test('放不進欄位的行：警告並列出', () {
      final data = _vault();
      final reply = place(
        data,
        '淺草寺',
      ).replaceFirst('早上人少', '人多').replaceFirst('- 網址：', '- 營業時間：9-17\n- 網址：');
      final change = _single(data, reply);
      expect(change.warnings.join(), contains('營業時間：9-17'));
    });

    test('預算不是數字：不能套用', () {
      final data = _vault();
      final reply = place(data, '示範飯店').replaceFirst('36000', '很貴');
      final change = _single(data, reply);
      expect(change.state, AiChangeState.blocked);
      expect(change.problem, contains('數字'));
    });
  });

  group('新景點', () {
    const body =
        '### 藏前咖啡\n- 地址：東京都台東區\n- 經緯度：35.7, 139.7\n- 地圖ID：abc\n- 備註：安靜';

    test('選類別，座標留空', () {
      final data = _vault();
      final reply = _segment('place/景點-東京#藏前咖啡', body);
      final change = _single(data, reply);
      expect(change.state, AiChangeState.ready);
      expect(change.sectionOptions, contains('🍜 美食推薦'));
      expect(change.placement!.placeSection, change.sectionOptions.first);
      expect(change.notes.single, contains('座標'));
      final files = _apply(
        data,
        reply,
        placements: {0: const AiPlacement(placeSection: '🍜 美食推薦')},
      );
      final text = files.updated[_places]!;
      expect(text, isNot(contains('35.7, 139.7\n')));
      expect(text, isNot(contains('abc')));
      final at = text.indexOf('### 藏前咖啡');
      expect(at, greaterThan(text.indexOf('## 🍜 美食推薦')));
      expect(at, lessThan(text.indexOf('## 🚉 交通資訊')));
    });

    test('已經有同名的', () {
      final change = _single(
        _vault(),
        _segment('place/景點-東京#淺草寺', '### 淺草寺\n- 備註：甲'),
      );
      expect(change.state, AiChangeState.blocked);
    });
  });

  group('待選行程', () {
    test('換全文，保留檔尾換行', () {
      final data = _vault();
      final reply = _out(data, [
        const AiWish('谷根千散步'),
      ]).replaceFirst('根津神社', '根津神社（賞花）');
      final files = _apply(data, reply);
      final path = files.updated.keys.single;
      expect(path, '待選行程/谷根千散步.md');
      expect(
        files.updated[path],
        data.contents[path]!.replaceFirst('根津神社', '根津神社（賞花）'),
      );
    });

    test('新的建在待選資料夾，檔名安全', () {
      final files = _apply(_vault(), _segment('wish/../../a:b', '- **甲**'));
      expect(files.created, {'待選行程/a b.md': '- **甲**\n'});
      expect(
        _apply(
          _vault(folder: null),
          _segment('wish/箱根', '- **甲**'),
        ).created.keys,
        ['待選行程/箱根.md'],
      );
    });

    test('新的和既有的同名：內容相同是沒有變動，不同就加數字', () {
      final data = _vault();
      final same = _out(data, [
        const AiWish('川越一日'),
      ]).replaceFirst(RegExp('v=[0-9a-f]{8}'), 'new');
      expect(_single(data, same).state, AiChangeState.unchanged);
      expect(_apply(data, _segment('wish/川越一日', '- **甲**')).created.keys, [
        '待選行程/川越一日2.md',
      ]);
    });

    test('內容會變成行程筆記：不能套用', () {
      final change = _single(
        _vault(),
        _segment('wish/箱根', '## 📋 行程概要\n\n### 📆 2027/04/01（四）\n- 甲'),
      );
      expect(change.state, AiChangeState.blocked);
    });
  });

  group('出門提醒', () {
    final onlyDay = _segment(
      'day/2027-03-12',
      parseAiReply(_fixture('淺草寺延後')).first.body,
      mark: 'v=feb795ac',
    );

    test('只改行程：提醒還是舊的，要說明但不影響勾選', () {
      final change = _single(_vault(), onlyDay);
      expect(change.warnings, isEmpty);
      expect(change.notes.single, allOf(contains('出門：'), contains('14:30')));
    });

    test('兩段一起改就不用說；取消勾選待辦又會出現', () {
      final data = _vault();
      final segments = parseAiReply(_fixture('淺草寺延後'));
      expect(reviewAiReply(data, segments).first.notes, isEmpty);
      expect(
        reviewAiReply(data, segments, selected: {0}).first.notes,
        hasLength(1),
      );
    });

    test('項目被移走也要說', () {
      final data = _vault();
      final reply = _out(
        data,
        [_day(12)],
      ).replaceFirst(RegExp(r'- 15:30-17:30 \[\[景點-東京#淺草寺\]\]\n(  .*\n)*'), '');
      expect(_single(data, reply).notes.join(), contains('出門：'));
    });
  });

  test('解析就有問題的段落照樣列出原因', () {
    final change = _single(_vault(), '@@蕉遊 day/2027-03-12 v=feb795ac\n- 甲');
    expect(change.state, AiChangeState.blocked);
    expect(change.problem, contains('不完整'));
  });

  test('不能套用的段落硬要套用會丟例外', () {
    expect(
      () => _apply(_vault(), _segment('day/2027-03-12', '- 甲')),
      throwsStateError,
    );
  });

  test('檔名去掉不能用的字', () {
    expect(safeFileStem('../../a:b'), 'a b');
    expect(safeFileStem('...'), isNotEmpty);
  });
}

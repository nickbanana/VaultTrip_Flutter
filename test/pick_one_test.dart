import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/pick_one.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/reschedule_files.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

import 'support/fakes.dart';
import 'support/sync_vault.dart';

const _places = '## 🗺️ 周邊地點\n\n\n### 築地\n- 網址：\n\n\n### 淺草寺\n- 網址：\n';

String _trip(Map<int, String> days, {String todos = ''}) =>
    '## 📋 行程概要\n\n${[for (final e in days.entries) '### 📆 2027/03/${e.key}（日）\n\n${e.value}\n'].join('\n')}'
    '${todos.isEmpty ? '' : '\n## ✅ 待辦事項\n\n$todos'}';

void main() {
  final VaultSchema schema = builtInSchema;

  ParsedNote parse(String path, String content) =>
      SchemaParser(schema).parse(filePath: path, content: content);

  /// 從 [from] 那天第 [index] 個 block 找；回傳 `日:block index`
  List<String> find(Map<String, String> files, int from, {int index = 0}) {
    final notes = [
      for (final e in files.entries) parse(e.key, e.value),
      parse('東京.md', _places),
    ];
    final days = collectCalendarDays(notes.whereType<ItineraryNote>(), schema);
    final day = days.firstWhere((d) => d.date.day == from);
    return [
      for (final m in findPickOne(
        notes: notes,
        schema: schema,
        linkIndex: VaultLinkIndex(filePaths: [...files.keys, '東京.md']),
        body: DayBody.parse(day.view.content!),
        index: index,
        sourcePath: day.note.filePath,
        isCurrent: (d) => d.date == day.date,
      ))
        '${m.day.date.day}:${m.index}',
    ];
  }

  group('findPickOne', () {
    test('景點相同、兩邊都寫擇一：跨檔案、標題不同也算', () {
      expect(
        find({
          'a.md': _trip({
            14: '- 09:00 [[東京#築地]]\n  - 14、16、17 擇一',
            16: '- 早餐\n- 早餐 [[東京#築地|築地市場]]\n  - 擇一',
          }),
          'b.md': _trip({17: '- [[東京#築地]]\n  - 擇一'}),
        }, 14),
        ['16:1', '17:0'],
      );
    });

    test('只有一邊寫擇一、景點不同：不算', () {
      const pick = '- [[東京#築地]]\n  - 擇一';
      expect(
        find({
          'a.md': _trip({
            14: pick,
            15: '- [[東京#築地]]',
            16: '- [[東京#淺草寺]]\n  - 擇一',
          }),
        }, 14),
        isEmpty,
      );
      expect(
        find({
          'a.md': _trip({14: '- [[東京#築地]]', 15: pick}),
        }, 14),
        isEmpty,
      );
    });

    test('擇一寫在更深一層或備案：不算這一項的', () {
      for (final text in [
        '- [[東京#築地]]\n  - 吃什麼\n    - 擇一',
        '- [[東京#築地]]\n  - 備案 兩家擇一',
      ]) {
        expect(
          find({
            'a.md': _trip({14: text, 15: '- [[東京#築地]]\n  - 擇一'}),
          }, 14),
          isEmpty,
        );
      }
    });

    test('沒有景點就比標題', () {
      expect(
        find({
          'a.md': _trip({
            14: '- 09:00-10:00 **逛街**\n  - 擇一',
            15: '- 13:00 逛街\n  - 擇一',
            16: '- 逛街買鞋\n  - 擇一',
          }),
        }, 14),
        ['15:0'],
      );
    });

    test('方案底下的項目找得到，說明裡提到的不算', () {
      expect(
        find({
          'a.md': _trip({
            14: '- [[東京#築地]]\n  - 擇一',
            15:
                '- Plan A：晴天\n  - 09:00 [[東京#築地]]\n    - 擇一\n'
                '- Plan B：雨天\n  - Plan B1：近的\n    - [[東京#築地]]\n      - 擇一\n'
                '- 午餐\n  - [[東京#築地]]\n    - 擇一',
          }),
        }, 14),
        ['15:1', '15:5'],
      );
    });
  });

  UnitRef ref(String content, int day, int index) {
    final block = findDayBlocks(
      content,
      schema,
    ).firstWhere((b) => b.raw.contains('/03/$day'));
    return UnitRef(
      day: DayRef(section: block.section, raw: block.raw, occurrence: 0),
      index: index,
      date: DateTime(2027, 3, day),
    );
  }

  test('dropUnitsInFile：好幾天、同一天兩項、出門提醒一次拿掉；CRLF 與其他文字不變', () {
    final content = _trip(
      {
        14: '- [[東京#築地]]\n  - 擇一',
        15: '- 早餐\n- 09:00 [[東京#築地]]\n  - 擇一\n- 午餐\n- [[東京#築地]]\n  - 擇一',
        16: '- [[東京#築地]]\n  - 擇一\n- 晚餐',
      },
      todos:
          '- [ ] 出門：[[東京#築地]] #出門 📅 2027-03-14 ⏰ 2027-03-14 08:00\n'
          '- [ ] 出門：[[東京#築地]] #出門 📅 2027-03-16 ⏰ 2027-03-16 08:00\n'
          '- [ ] 買票\n',
    ).replaceAll('\n', '\r\n');
    final result = dropUnitsInFile(
      content: content,
      schema: schema,
      units: [ref(content, 15, 1), ref(content, 16, 0), ref(content, 15, 4)],
    );
    expect(
      result.replaceAll('\r\n', '\n'),
      _trip(
        {14: '- [[東京#築地]]\n  - 擇一', 15: '- 早餐\n- 午餐', 16: '- 晚餐'},
        todos:
            '- [ ] 出門：[[東京#築地]] #出門 📅 2027-03-14 ⏰ 2027-03-14 08:00\n'
            '- [ ] 買票\n',
      ),
    );
    expect(result.replaceAll('\r\n', ''), isNot(contains('\n')));
  });

  group('dropUnits', () {
    late Directory vault;
    late _Storage storage;
    const pick = '- [[東京#築地]]\n  - 擇一';
    final contents = {
      'a.md': _trip({14: pick, 15: '- 早餐\n$pick'}),
      'b.md': _trip({16: pick}),
      'c.md': _trip({17: pick}),
    };

    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_pick_one');
      addTearDown(() => vault.delete(recursive: true));
      for (final e in contents.entries) {
        File('${vault.path}/${e.key}').writeAsStringSync(e.value);
      }
      storage = _Storage(vault.path);
    });

    Map<String, String> files() => {
      for (final name in contents.keys)
        name: File('${vault.path}/$name').readAsStringSync(),
    };

    Future<void> drop() => dropUnits(
      storage: storage,
      schema: schema,
      keepPath: 'a.md',
      keep: ref(contents['a.md']!, 14, 0).day,
      drops: {
        'a.md': [ref(contents['a.md']!, 15, 1)],
        'b.md': [ref(contents['b.md']!, 16, 0)],
        'c.md': [ref(contents['c.md']!, 17, 0)],
      },
    );

    test('每個檔案都拿掉、原檔有備份、留下的不動', () async {
      await drop();
      final after = files();
      expect(after['a.md'], _trip({14: pick, 15: '- 早餐'}));
      expect(after['b.md'], isNot(contains('築地')));
      expect(after['c.md'], isNot(contains('築地')));
      final backup = Directory(
        '${vault.path}/.vault_trip/backups',
      ).listSync(recursive: true).whereType<File>();
      expect({
        for (final f in backup) f.readAsStringSync(),
      }, contents.values.toSet());
    });

    test('要留的那天已經被改掉：什麼都不改', () async {
      final gone = _trip({14: '- 早餐', 15: '- 早餐\n$pick'});
      File('${vault.path}/a.md').writeAsStringSync(gone);
      await expectLater(drop(), throwsA(isA<DayNotFoundException>()));
      expect(files(), {...contents, 'a.md': gone});
    });

    test('後面的檔案對不上：試算就停，前面的也不改', () async {
      final changed = contents['c.md']!.replaceFirst('擇一', '取消');
      File('${vault.path}/c.md').writeAsStringSync(changed);
      await expectLater(drop(), throwsA(isA<DayNotFoundException>()));
      expect(files(), {...contents, 'c.md': changed});
    });

    test('寫到一半失敗：說明哪些改好了，沒改的保持原樣', () async {
      storage.failOn = 'b.md';
      await expectLater(
        drop(),
        throwsA(
          isA<PartlyDroppedException>().having((e) => e.done, 'done', {'a.md'}),
        ),
      );
      expect(files()['b.md'], contents['b.md']);
      expect(files()['c.md'], contents['c.md']);
    });

    test('寫入途中要留的那天被改掉：不再往下刪', () async {
      storage.onWrite = (path) {
        if (path != 'a.md') return;
        final file = File('${vault.path}/a.md');
        file.writeAsStringSync(
          file.readAsStringSync().replaceFirst(pick, '- 早餐'),
        );
      };
      await expectLater(drop(), throwsA(isA<PartlyDroppedException>()));
      expect(files()['b.md'], contents['b.md']);
      expect(files()['c.md'], contents['c.md']);
    });

    test('第一個檔案就寫不進去：原本的錯誤，什麼都沒改', () async {
      storage.failOn = 'a.md';
      await expectLater(drop(), throwsA(isA<VaultStorageException>()));
      expect(files(), contents);
    });
  });
}

class _Storage extends SyncVaultStorage {
  String? failOn;
  void Function(String path)? onWrite;
  _Storage(super.rootPath);

  @override
  Future<void> writeString(String path, String content) async {
    if (path == failOn) throw VaultStorageException(path, '寫不進去');
    await super.writeString(path, content);
    onWrite?.call(path);
  }
}

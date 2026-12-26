import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/itinerary/day_list.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/onboarding/new_trip.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/new_note.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

import 'support/fakes.dart';
import 'support/sync_vault.dart';

NewTrip _trip({
  int from = 19,
  int to = 21,
  List<String> regions = const ['東京', '箱根'],
  String unit = '円',
  String rateUnit = '台幣',
  double? rate = 0.21,
  bool oneFilePerDay = true,
  String name = '',
}) => NewTrip(
  start: DateTime(2027, 2, from),
  end: DateTime(2027, 2, to),
  regions: regions,
  unit: unit,
  rateUnit: rateUnit,
  rate: rate,
  oneFilePerDay: oneFilePerDay,
  name: name,
);

void main() {
  test('區域：分隔、重複、空白、已經寫了「景點-」', () {
    expect(parseRegions(' 東京、箱根，東京  景點-橫濱,、'), ['東京', '箱根', '橫濱']);
    expect(parseRegions(''), isEmpty);
    expect(nameProblem('東京'), isNull);
    for (final bad in ['a/b', '..', r'a\b', '東京?']) {
      expect(nameProblem(bad), isNotNull, reason: bad);
    }
  });

  test('天數：跨月、跨年都對，含頭尾', () {
    expect(tripDays(DateTime(2026, 12, 30), DateTime(2027, 1, 2)), [
      DateTime(2026, 12, 30),
      DateTime(2026, 12, 31),
      DateTime(2027),
      DateTime(2027, 1, 2),
    ]);
    expect(
      tripDays(DateTime(2027, 2, 19), DateTime(2027, 2, 19)),
      hasLength(1),
    );
  });

  group('schema', () {
    List<String> changed(String before, String after) {
      final a = before.split('\n').toSet();
      return [
        for (final line in after.split('\n'))
          if (!a.contains(line)) line.trim(),
      ];
    }

    test('日圓換台幣：只多了 folders，值都對；CRLF 也可以', () {
      for (final source in [
        builtInSchemaSource.replaceAll('\r\n', '\n'),
        builtInSchemaSource.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n'),
      ]) {
        final text = newTripSchema(source, _trip());
        final schema = SchemaLoader().parse(text);
        expect(schema.dayItem.expenses.rate, 0.21);
        expect(
          (
            schema.folders.itinerary,
            schema.folders.places,
            schema.folders.wishlist,
          ),
          ('行程', '景點', '待選行程'),
        );
        expect(changed(source, text).toSet(), {
          'folders:',
          'itinerary: "行程"',
          'places: "景點"',
          'wishlist: "待選行程"',
          'unit: "円"',
          'unit: "台幣"',
        });
        expect(source.contains('\r\n'), text.contains('\r\n'));
        expect(
          text.replaceAll('\r\n', '').contains('\n'),
          !source.contains('\r\n'),
        );
      }
    });

    test('別的幣別：花費與預算的單位都換；沒有匯率就先不換算', () {
      final schema = SchemaLoader().parse(
        newTripSchema(builtInSchemaSource, _trip(unit: '韓元', rate: null)),
      );
      expect(schema.dayItem.expenses.unit, '韓元');
      expect(schema.dayItem.expenses.rateUnit, '台幣');
      expect(schema.dayItem.expenses.rate, isNull);
      expect(budgetUnit(schema.placeItem), '韓元');
    });

    test('兩個幣別相同：不換算', () {
      final text = newTripSchema(
        builtInSchemaSource,
        _trip(unit: '台幣', rate: 1),
      );
      expect(text, isNot(contains('rate_to:')));
      expect(SchemaLoader().parse(text).dayItem.expenses.rate, isNull);
    });
  });

  group('檔案', () {
    test('一天一份：檔名、順序，都認得出來', () {
      final files = newTripFiles(builtInSchemaSource, _trip());
      expect(files.keys, [
        'schema.yml',
        '景點/景點-東京.md',
        '景點/景點-箱根.md',
        '代購清單.md',
        '行程/行程-0219.md',
        '行程/行程-0220.md',
        '行程/行程-0221.md',
      ]);
      final schema = SchemaLoader().parse(files['schema.yml']!);
      final notes = [
        for (final e in files.entries.skip(1))
          SchemaParser(schema).parse(filePath: e.key, content: e.value),
      ];
      expect(notes.whereType<LocationNote>(), hasLength(2));
      expect(shoppingNotes(notes, schema), hasLength(1));
      final list = buildDayList(notes.whereType<ItineraryNote>(), schema);
      expect(
        [for (final g in list.groups) ...g.days.map((d) => d.date.day)],
        [19, 20, 21],
      );
      expect(list.undated, isEmpty);
    });

    test('整趟一份、沒有區域', () {
      final files = newTripFiles(
        builtInSchemaSource,
        _trip(regions: [], oneFilePerDay: false, name: ' 東京冬遊 '),
      );
      expect(files.keys, ['schema.yml', '代購清單.md', '行程/行程-東京冬遊.md']);
      final note =
          SchemaParser(
                builtInSchema,
              ).parse(filePath: 'x.md', content: files.values.last)
              as ItineraryNote;
      expect(dayCountOf(note), 3);
    });

    test('最多天數時檔名不重複', () {
      final files = newTripFiles(
        builtInSchemaSource,
        NewTrip(
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, maxTripDays),
        ),
      );
      expect(files, hasLength(maxTripDays + 2));
    });
  });

  group('寫入', () {
    late Directory vault;
    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_new_trip');
      addTearDown(() => vault.delete(recursive: true));
    });
    String read(String path) => File('${vault.path}/$path').readAsStringSync();

    test('一半失敗：說明是哪個；再試一次補完，已經有的不覆蓋', () async {
      final files = newTripFiles(builtInSchemaSource, _trip());
      final storage = _Storage(vault.path)..failOn = '行程/行程-0220.md';
      final progress = <int>[];
      await expectLater(
        createTripFiles(storage, files, onProgress: progress.add),
        throwsA(
          isA<TripCreationException>()
              .having((e) => e.done, 'done', 5)
              .having((e) => e.path, 'path', '行程/行程-0220.md'),
        ),
      );
      expect(progress, [1, 2, 3, 4, 5]);
      File('${vault.path}/代購清單.md').writeAsStringSync('我改過');
      storage.failOn = null;
      await createTripFiles(storage, files);
      expect(read('代購清單.md'), '我改過');
      for (final path in files.keys.where((p) => p != '代購清單.md')) {
        expect(read(path), files[path], reason: path);
      }
    });

    test('待選行程：內容格式；同名加數字；會被認成景點清單的不寫', () async {
      final storage = _Storage(vault.path);
      final content = newWishContent(
        region: '川越',
        description: '第一行\r\n第二行',
        points: ['[[景點-東京#上野公園|上野公園]]', '蔵造り'],
      );
      expect(
        content,
        '區域：川越\n\n## 說明\n\n第一行\n第二行\n\n## 路線\n\n'
        '- [[景點-東京#上野公園|上野公園]]\n- **蔵造り**\n',
      );
      expect(newWishContent(), '## 路線\n');
      Future<String> create(String content) => createWish(
        storage: storage,
        schema: builtInSchema,
        folder: '待選行程',
        name: '川越一日',
        content: content,
      );
      expect(await create(content), '待選行程/川越一日.md');
      expect(await create(content), '待選行程/川越一日2.md');
      await expectLater(
        create(newWishContent(description: '## 🏨 住宿\n\n### 甲')),
        throwsFormatException,
      );
    });
  });
}

class _Storage extends SyncVaultStorage {
  String? failOn;
  _Storage(super.rootPath);

  @override
  Future<bool> createIfMissing(String path, String content) async {
    if (path == failOn) throw VaultStorageException(path, '寫不進去');
    return super.createIfMissing(path, content);
  }
}

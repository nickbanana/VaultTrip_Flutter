import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

void main() {
  late VaultSchema schema;
  late List<ParsedNote> sampleNotes;
  late VaultLinkIndex sampleIndex;
  late List<WishlistTrip> sampleTrips;
  late List<PlaceCandidate> samplePlaces;

  setUpAll(() {
    schema = SchemaLoader().parse(
      File('docs/sample-trip/schema.yml').readAsStringSync(),
    );
    const root = 'docs/sample-trip';
    final parser = SchemaParser(schema);
    final paths = <String>[];
    final notes = <ParsedNote>[];
    for (final f in Directory(
      root,
    ).listSync(recursive: true).whereType<File>()) {
      final rel = f.path.substring(root.length + 1).replaceAll('\\', '/');
      paths.add(rel);
      if (rel.endsWith('.md')) {
        notes.add(parser.parse(filePath: rel, content: f.readAsStringSync()));
      }
    }
    sampleNotes = notes;
    sampleIndex = VaultLinkIndex(filePaths: paths);
    sampleTrips = collectWishlist(
      notes: sampleNotes,
      schema: schema,
      index: sampleIndex,
      folder: defaultWishlistFolder,
    );
    samplePlaces = collectPlaceCandidates(
      notes: sampleNotes,
      schema: schema,
      index: sampleIndex,
    );
  });

  group('returnFileStem', () {
    test('含特殊字元與連結時清掉特殊字元、保留標題', () {
      expect(returnFileStem('A/B? [[景點-東京#築地|築地]]'), 'A B');
    });

    test('只有連結時用景點名稱', () {
      expect(returnFileStem('[[景點-東京#築地場外市場]]'), '築地場外市場');
    });

    test('全是不能當檔名的字時退回預設名稱', () {
      expect(returnFileStem('../..'), '退回的行程');
      expect(returnFileStem('///???'), '退回的行程');
    });

    test('過長時截到 60 字內', () {
      expect(returnFileStem('あ' * 80).runes.length, 60);
    });
  });

  group('returnDetails', () {
    test('去掉只寫時間暫定的行，保留夾帶其他文字的時間暫定', () {
      expect(
        returnDetails([
          '- 09:30 甲',
          '  - 時間暫定',
          '  - （時間暫定。）',
          '  - 時間暫定，訂位後再調',
          '  - 先抽號碼牌',
        ]),
        ['  - 時間暫定，訂位後再調', '  - 先抽號碼牌'],
      );
    });

    test('去掉既有待選檔案已經有的點（沒有子項目的才去）', () {
      final yanaka = sampleTrips.firstWhere((t) => t.title == '谷根千散步');
      expect(
        returnDetails([
          '- [[谷根千散步]]',
          '  - [[景點-東京#上野公園|上野公園]]',
          '  - 根津神社',
          '  - [[景點-東京#阿美橫町|阿美橫町]]',
          '    - 要買零食',
          '  - 自訂備註',
        ], existing: yanaka),
        ['  - [[景點-東京#阿美橫町|阿美橫町]]', '    - 要買零食', '  - 自訂備註'],
      );
    });

    test('退回既有檔案：項目那一行除了連結還有文字時，連同時間一起帶', () {
      final yanaka = sampleTrips.firstWhere((t) => t.title == '谷根千散步');
      expect(
        returnDetails([
          '- 18:30 跟朋友吃飯 [[景點-東京#阿美橫町]] 訂位 1234',
          '    - 先抽號碼牌',
        ], existing: yanaka),
        ['    - 18:30 跟朋友吃飯 [[景點-東京#阿美橫町]] 訂位 1234', '    - 先抽號碼牌'],
      );
      expect(returnDetails(['- 18:30 晚餐 [[景點-東京#阿美橫町]]'], existing: yanaka), [
        '  - 18:30 晚餐 [[景點-東京#阿美橫町]]',
      ]);
      expect(
        returnDetails(['- 18:30 [[景點-東京#阿美橫町]]'], existing: yanaka),
        isEmpty,
      );
    });
  });

  group('newWishlistContent', () {
    test('有景點連結、日期與時間', () {
      expect(
        newWishlistContent(
          unitLines: [
            '- 09:30-11:00 [[景點-東京#築地場外市場]]',
            '  - 時間暫定',
            '  - 先抽號碼牌',
          ],
          time: TimeRange(ClockTime.hm(9, 30), ClockTime.hm(11, 0)),
          date: DateTime(2027, 3, 14),
          hasPlace: true,
        ),
        '## 說明\n\n原本排在 2027/03/14 09:30-11:00。\n\n## 路線\n\n'
        '- [[景點-東京#築地場外市場]]\n  - 先抽號碼牌\n',
      );
    });

    test('沒有景點連結時寫成粗體；沒有時間與沒有日期各自正確', () {
      expect(
        newWishlistContent(
          unitLines: ['- 14:30 下午茶'],
          time: null,
          date: DateTime(2027, 3, 14),
          hasPlace: false,
        ),
        '## 說明\n\n原本排在 2027/03/14。\n\n## 路線\n\n- **下午茶**\n',
      );
      expect(
        newWishlistContent(
          unitLines: ['- 14:30 下午茶'],
          time: TimeRange(ClockTime.hm(14, 30)),
          date: null,
          hasPlace: false,
        ),
        '## 路線\n\n- **下午茶**\n',
      );
    });

    test('建出的新檔經 collectWishlist 讀回：有連結抓得到景點，無連結歸在未分區', () {
      final withPlace = newWishlistContent(
        unitLines: ['- 09:30 [[景點-東京#築地場外市場]]'],
        time: TimeRange(ClockTime.hm(9, 30)),
        date: DateTime(2027, 3, 14),
        hasPlace: true,
      );
      final noPlace = newWishlistContent(
        unitLines: ['- 14:30 下午茶'],
        time: TimeRange(ClockTime.hm(14, 30)),
        date: DateTime(2027, 3, 14),
        hasPlace: false,
      );
      final extra = [
        GenericNote(filePath: '待選行程/築地.md', title: '築地', rawContent: withPlace),
        GenericNote(filePath: '待選行程/下午茶.md', title: '下午茶', rawContent: noPlace),
      ];
      final notes = <ParsedNote>[...sampleNotes, ...extra];
      final idx = VaultLinkIndex(
        filePaths: [for (final n in notes) n.filePath],
      );
      final trips = collectWishlist(
        notes: notes,
        schema: schema,
        index: idx,
        folder: defaultWishlistFolder,
      );
      final tsukiji = trips.firstWhere((t) => t.title == '築地');
      expect(tsukiji.points.map((p) => p.name), ['築地場外市場']);
      expect(tsukiji.region, '景點-東京');

      final tea = trips.firstWhere((t) => t.title == '下午茶');
      expect(tea.points.map((p) => p.name), ['下午茶']);
      expect(tea.region, wishlistNoRegion);
    });
  });

  group('appendReturnDetails', () {
    test('原本最後是清單項目：直接接在後面', () {
      expect(
        appendReturnDetails(
          '## 路線\n- 甲\n',
          date: DateTime(2027, 3, 14),
          details: ['  - 先抽號碼牌'],
        ),
        '## 路線\n- 甲\n- 2027/03/14 退回時的說明\n  - 先抽號碼牌\n',
      );
    });

    test('原本最後是段落：中間空一行；無結尾換行與 CRLF 都正確', () {
      expect(
        appendReturnDetails(
          '## 說明\n一段話',
          date: DateTime(2027, 3, 14),
          details: ['  - 備註'],
        ),
        '## 說明\n一段話\n\n- 2027/03/14 退回時的說明\n  - 備註\n',
      );
      expect(
        appendReturnDetails(
          '## 路線\r\n- 甲\r\n',
          date: DateTime(2027, 3, 14),
          details: ['  - 備註'],
        ),
        '## 路線\r\n- 甲\r\n- 2027/03/14 退回時的說明\r\n  - 備註\r\n',
      );
    });
  });

  group('findReturnTrips（範例旅途）', () {
    test('景點相同 → 谷根千散步（linked false）；直接連檔 → linked true；無連結 → 空', () {
      final tripContent = File(
        'docs/sample-trip/行程-東京春遊.md',
      ).readAsStringSync();
      final day1 = DayBody.parse(
        dayBodyOf(findDayBlocks(tripContent, schema).first),
      );

      // 3/12 晚餐（block 9）連到阿美橫町 → 谷根千散步
      final dinner = findReturnTrips(
        body: day1,
        index: 9,
        trips: sampleTrips,
        places: samplePlaces,
        linkIndex: sampleIndex,
        sourcePath: '行程-東京春遊.md',
      );
      expect(dinner.linked, isFalse);
      expect(dinner.trips.map((t) => t.title), ['谷根千散步']);

      // 3/12 住宿（block 12）沒有景點連結
      final stay = findReturnTrips(
        body: day1,
        index: 12,
        trips: sampleTrips,
        places: samplePlaces,
        linkIndex: sampleIndex,
        sourcePath: '行程-東京春遊.md',
      );
      expect(stay.linked, isFalse);
      expect(stay.trips, isEmpty);

      // 直接連到待選檔案
      final direct = findReturnTrips(
        body: DayBody.parse('- [[谷根千散步]]'),
        index: 0,
        trips: sampleTrips,
        places: samplePlaces,
        linkIndex: sampleIndex,
        sourcePath: '行程-東京春遊.md',
      );
      expect(direct.linked, isTrue);
      expect(direct.trips.map((t) => t.title), ['谷根千散步']);
    });
  });
}

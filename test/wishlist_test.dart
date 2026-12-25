import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

void main() {
  const sample = 'docs/sample-trip';
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
  final parser = SchemaParser(schema);
  const files = ['行程-東京春遊.md', '景點-東京.md', '待選行程/谷根千散步.md', '待選行程/川越一日.md'];
  ParsedNote parse(String name, [String? content]) => parser.parse(
    filePath: name,
    content: content ?? File('$sample/$name').readAsStringSync(),
  );
  final index = VaultLinkIndex(filePaths: files);

  List<WishlistTrip> collect({List<ParsedNote>? extra, String? itinerary}) =>
      collectWishlist(
        notes: [
          itinerary == null ? parse(files[0]) : parse(files[0], itinerary),
          parse(files[1]),
          parse(files[2]),
          parse(files[3]),
          ...?extra,
        ],
        schema: schema,
        index: index,
        folder: '待選行程',
      );

  test('範例的待選行程：有景點連結的依景點清單，沒有的用「區域：」那行', () {
    final trips = collect();
    expect(trips.map((t) => t.title), ['川越一日', '谷根千散步']);
    expect(trips[0].region, '川越');
    expect(trips[1].region, '景點-東京');
    expect(trips.every((t) => !t.scheduled), isTrue);
  });

  test('點：景點連結用連結，粗體第一層項目用純文字，交通、適合預設不勾', () {
    final trips = collect();
    final a = trips[1].points;
    expect(a.map((p) => p.name), ['上野公園', '阿美橫町', '根津神社', '交通']);
    expect(a[0].wikilink, '[[景點-東京#上野公園|上野公園]]');
    expect(a[2].wikilink, isNull);
    expect(a[2].text, '根津神社');
    expect(a.map((p) => p.defaultChecked), [true, true, true, false]);
    final b = trips[0].points;
    expect(b.map((p) => p.name), ['交通', '蔵造りの町並み', '菓子屋横丁']);
    expect(b.every((p) => p.wikilink == null), isTrue);
  });

  test('說明裡連到別的筆記的連結不會被當成點或區域', () {
    final note = GenericNote(
      filePath: '待選行程/多日.md',
      title: '多日',
      rawContent: '## 說明\n可跟 [[D03_日期]] 對調\n\n## 路線\n- **某處**：好玩\n',
    );
    final trips = collect(extra: [note]);
    final t = trips.firstWhere((t) => t.title == '多日');
    expect(t.region, wishlistNoRegion);
    expect(t.points.map((p) => p.name), ['某處']);
  });

  group('「區域：」那行', () {
    WishlistTrip trip(String content) => collect(
      extra: [
        GenericNote(filePath: '待選行程/測試.md', title: '測試', rawContent: content),
      ],
    ).firstWhere((t) => t.title == '測試');

    test('沒有景點連結時用它分區；可以是清單項目、半形冒號、CRLF', () {
      for (final line in ['區域：小田原', '- 區域：小田原', '區域: 小田原  ']) {
        final t = trip('$line\r\n\r\n## 路線\r\n- **小田原城**：天守閣\r\n');
        expect(t.region, '小田原', reason: line);
        expect(t.points.map((p) => p.name), ['小田原城']);
      }
    });

    test('有景點連結時以景點清單為準', () {
      expect(trip('區域：小田原\n- [[景點-東京#上野公園]]').region, '景點-東京');
    });

    test('沒寫、留空、縮排或句子中間的都不算', () {
      for (final content in [
        '- **某處**：好玩',
        '區域：\n- **某處**：好玩',
        '- **某處**\n  - 區域：小田原',
        '這個區域：小田原',
      ]) {
        expect(trip(content).region, wishlistNoRegion, reason: content);
      }
    });
  });

  test('資料夾外的一般筆記不算', () {
    final other = GenericNote(
      filePath: '其他/筆記.md',
      title: '筆記',
      rawContent: '- **x**',
    );
    expect(collect(extra: [other]).map((t) => t.title), isNot(contains('筆記')));
  });

  test('排進某天：一行連回原檔，底下縮排勾選的點；原檔不用動', () {
    final trip = collect().firstWhere((t) => t.title == '谷根千散步');
    final link = wishlistTripWikilink(trip, index);
    expect(link, '[[谷根千散步]]');
    final body = DayBody.parse('- 09:00 早餐\n- 10:00 出發');
    final edited = addWishlistToDayBody(body, link, [
      '[[景點-東京#上野公園|上野公園]]',
      '根津神社',
    ]);
    expect(
      edited.toText(),
      '- 09:00 早餐\n- 10:00 出發\n- [[谷根千散步]]\n'
      '  - [[景點-東京#上野公園|上野公園]]\n  - 根津神社',
    );
    expect(
      addWishlistToDayBody(body, link, []).toText(),
      '- 09:00 早餐\n- 10:00 出發\n- [[谷根千散步]]',
    );
  });

  test('已排的日期：單日內容連到這個檔案就算，其他檔案不算', () {
    final src = File('$sample/${files[0]}').readAsStringSync();
    final edited = src.replaceFirst(
      '- 回到家要記得把待辦事項勾掉',
      '- 回到家要記得把待辦事項勾掉\n- [[谷根千散步]]\n  - [[景點-東京#上野公園|上野公園]]',
    );
    expect(edited, isNot(src));
    final trips = collect(itinerary: edited);
    expect(trips[1].scheduled, isTrue);
    expect(trips[1].scheduledDates.map((d) => '${d.month}/${d.day}'), ['3/14']);
    expect(trips[0].scheduled, isFalse);
    expect(groupWishlistByRegion(trips, onlyUnscheduled: true).keys, ['川越']);
  });

  test('effectiveWishlistFolder：設定優先，否則找常見名稱', () {
    expect(effectiveWishlistFolder('我的', ['待選行程']), '我的');
    expect(effectiveWishlistFolder(null, ['a', '待選行程']), '待選行程');
    expect(effectiveWishlistFolder(null, ['a']), isNull);
  });
}

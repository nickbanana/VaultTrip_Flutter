import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/day_route.dart';
import 'package:vault_trip/services/itinerary/nearby_places.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

import 'support/fakes.dart';
import 'support/route_fixture.dart';

List<String> names(DayRoute r) => [for (final s in r.stops) s.place.name];

void main() {
  test('照時間排，不照檔案順序', () {
    final r = routeOf('- 14:00 [[P#乙]]\n- 09:00 [[P#甲]]');
    expect(names(r), ['甲', '乙']);
    expect([r.labelOf(0), r.labelOf(1)], ['2', '1']);
    expect(r.timed, isTrue);
  });

  test('同時間照檔案順序', () {
    expect(names(routeOf('- 10:00 [[P#乙]]\n- 10:00 [[P#甲]]')), ['乙', '甲']);
  });

  test('子項目的景點依序各算一站，備案的不算', () {
    final r = routeOf(
      '- 09:00 散步\n  - [[P#甲]]\n  - [[P#乙]]\n'
      '  - 備案 10:00 [[P#丙]]\n    - [[P#缺]]',
    );
    expect(names(r), ['甲', '乙']);
    expect(r.labelOf(0), '1–2');
  });

  test('相鄰同景點合併，隔了別站的不合併', () {
    final r = routeOf(
      '- 09:00-10:00 [[P#甲]]\n- 11:00-12:00 [[P#甲]]\n'
      '- 13:00 [[P#乙]]\n- 15:00 [[P#甲]]',
    );
    expect(names(r), ['甲', '乙', '甲']);
    expect(r.stops.first.blockIndexes, [0, 1]);
    expect((r.stops.first.start, r.stops.first.end), (540, 720));
    expect([for (var i = 0; i < 4; i++) r.labelOf(i)], ['1', '1', '2', '3']);
  });

  test('沒寫結束的站當作 30 分鐘，跨午夜到 24:00', () {
    final r = routeOf('- 09:00 [[P#甲]]\n- 23:00-01:00 [[P#乙]]');
    expect([for (final s in r.stops) s.end], [570, 1440]);
  });

  test('有時間的日子：全日的景點不編號', () {
    final r = routeOf('- 09:00 [[P#甲]]\n- 住宿 [[P#乙]]\n- 再看 [[P#甲]]');
    expect(names(r), ['甲']);
    expect([for (final p in r.loose) p.name], ['乙']);
    expect(r.labelOf(1), isNull);
    expect([for (final p in r.placesByBlock[1]!) p.name], ['乙']);
  });

  test('整天沒有時間：照檔案順序編號，timed 為 false', () {
    final r = routeOf('- [[P#乙]]\n- [[P#甲]]');
    expect(names(r), ['乙', '甲']);
    expect(r.timed, isFalse);
    expect(r.stops.first.start, isNull);
    expect(r.loose, isEmpty);
  });

  test('缺座標的佔號，但不在 located', () {
    final r = routeOf(
      '- 09:00 [[P#甲]]\n- 10:00 [[P#缺]]\n- 11:00 [[P#乙]]\n- 帶傘 [[P#缺]]',
    );
    expect([for (final s in r.stops) s.number], [1, 2, 3]);
    expect([for (final s in r.located) s.number], [1, 3]);
    expect([for (final p in r.missing) p.name], ['缺']);
  });

  test('方案標題裡的景點進 loose', () {
    final r = routeOf('- 09:00 [[P#甲]]', headings: ['逛街 [[P#丙]]', '[[P#甲]]']);
    expect([for (final p in r.loose) p.name], ['丙']);
  });

  test('空的一天', () {
    final r = routeOf('');
    expect(r.stops, isEmpty);
    expect(r.timed, isFalse);
  });

  group('飯店', () {
    ListedPlace place(String name) =>
        fixtureLookup(parseLinktext('P#$name'), sourcePath: null)!;
    DayRoute route(String content, List<String> starts, List<String> ends) =>
        routeOf(
          content,
          hotels: (
            starts: [for (final n in starts) place(n)],
            ends: [for (final n in ends) place(n)],
          ),
        );
    List<String> path(DayRoute r) => [for (final p in r.path) p.name];
    List<String> pins(DayRoute r) => [for (final p in r.hotelPins) p.name];

    test('接在頭尾，不編號', () {
      final r = route('- 09:00 [[P#甲]]\n- 12:00 [[P#乙]]', ['丙'], ['丙']);
      expect(path(r), ['丙', '甲', '乙', '丙']);
      expect(pins(r), ['丙']);
      expect(r.labelOf(0), '1');
    });

    test('第一站或最後一站就是飯店時不重複', () {
      final r = route('- 09:00 [[P#甲]]\n- 12:00 [[P#乙]]', ['甲'], ['乙']);
      expect(path(r), ['甲', '乙']);
      expect(pins(r), isEmpty);
      expect((r.startHotel, r.endHotel), (null, null));
    });

    test('飯店是中間的站：只有編號標記，線照樣連', () {
      final r = route(
        '- 09:00 [[P#甲]]\n- 11:00 [[P#丙]]\n- 12:00 [[P#乙]]',
        ['丙'],
        ['丙'],
      );
      expect(path(r), ['丙', '甲', '丙', '乙', '丙']);
      expect(pins(r), isEmpty);
    });

    test('當天沒有站：不同間才連線', () {
      expect(path(route('- 09:00 早餐', ['甲'], ['乙'])), ['甲', '乙']);
      expect(path(route('- 09:00 早餐', ['甲'], ['甲'])), isEmpty);
      expect(pins(route('- 09:00 早餐', ['甲'], ['甲'])), ['甲']);
    });

    test('沒有座標算進缺座標；分不出哪一間時只標點', () {
      final r = route('- 09:00 [[P#甲]]', ['缺'], ['乙', '丙']);
      expect([for (final p in r.missing) p.name], ['缺']);
      expect(path(r), isEmpty);
      expect(pins(r), ['乙', '丙']);
    });
  });

  test('unscheduledPlaces 不限距離、不含已排與沒座標的', () {
    const dir = 'docs/sample-trip';
    final names = ['行程-東京春遊.md', '行程-0316加碼一天.md', '景點-東京.md'];
    final parser = SchemaParser(builtInSchema);
    final found = unscheduledPlaces(
      notes: [
        for (final n in names)
          parser.parse(
            filePath: n,
            content: File('$dir/$n').readAsStringSync(),
          ),
      ],
      schema: builtInSchema,
      index: VaultLinkIndex(filePaths: names),
    );
    expect([for (final p in found) p.place.name], ['示範青年旅館', '上野公園']);
    expect(found.last.wikilink, '[[景點-東京#上野公園|上野公園]]');
  });
}

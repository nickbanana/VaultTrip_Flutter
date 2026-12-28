import 'support/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/note_transports.dart';
import 'package:vault_trip/services/itinerary/show_cards.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/transport_list.dart';
import 'package:vault_trip/widgets/itinerary/day_transport_box.dart';
import 'dart:io';

const _flight =
    '- 長榮 BR198 桃園 → 成田\n'
    '  - 出發：2027-03-12 08:30 桃園機場 T2\n'
    '  - 抵達：12:50 JST 成田機場 T1\n'
    '  - 訂位代號：ABC123\n'
    '  - 座位：32A\n'
    '  - 行李：托運 23 公斤\n'
    '  - 提前三小時到\n';

const _overnight =
    '- 夜行巴士\n'
    '  - 出發：2027-03-16 23:30 東京站\n'
    '  - 抵達：2027-03-17 06:10 京都站\n';

void main() {
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
  ItineraryNote note(String body, [String path = '行程.md']) =>
      SchemaParser(schema).parse(
            filePath: path,
            content:
                '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n- 早餐\n\n'
                '## 🚇 交通安排\n\n$body',
          )
          as ItineraryNote;

  group('transportsOfSection', () {
    test('名稱、出發與抵達（當地時間與地點）、訂位代號、座位、行李', () {
      final t = transportsOfSection(_flight).single;
      expect(t.name, '長榮 BR198 桃園 → 成田');
      expect(t.departure!.at, DateTime(2027, 3, 12, 8, 30));
      expect(t.departure!.hasTime, isTrue);
      expect(t.departure!.place, '桃園機場 T2');
      // 抵達只寫時間：和出發同一天；時區標記是日本時間
      expect(t.arrival!.at, DateTime(2027, 3, 12, 12, 50));
      expect(t.arrival!.zone, 'Asia/Tokyo');
      expect(t.arrival!.place, '成田機場 T1');
      expect(t.confirmation, 'ABC123');
      expect(t.seat, '32A');
      expect(t.luggage, '托運 23 公斤');
      expect(t.notes, ['提前三小時到']);
      expect(t.isBooked, isTrue);
    });

    test('欄位都選填；沒有出發或抵達日期的是一般文字', () {
      final list = transportsOfSection(
        '- 3/12：成田機場 → 淺草\n- 高鐵\n  - 出發：2027-03-12\n'
        '- 壞日期\n  - 出發：2027-02-30 08:00\n  - 抵達：25:00\n',
      );
      expect(list.map((t) => t.isBooked), [false, true, false]);
      final d = list[1].departure!;
      expect(d.hasTime, isFalse);
      expect(d.place, isNull);
    });

    test('地點可以是連結；抵達只寫時間要有出發日才看得懂，欄位順序不拘', () {
      final t = transportsOfSection(
        '- 船\n  - 抵達：09:00 港口\n  - 出發：2027-03-12 07:00 [[景點#碼頭]]\n',
      ).single;
      expect(t.arrival!.at, DateTime(2027, 3, 12, 9));
      expect(t.departure!.place, '[[景點#碼頭]]');
      final none = transportsOfSection('- 船\n  - 抵達：09:00 港口\n').single;
      expect(none.arrival, isNull);
      expect(none.isBooked, isFalse);
    });
  });

  group('日期', () {
    test('同一天：只有那天；過夜：出發到抵達兩天都算', () {
      final flight = transportsOfSection(_flight).single;
      expect(flight.coversDate(DateTime(2027, 3, 12, 23)), isTrue);
      expect(flight.coversDate(DateTime(2027, 3, 13)), isFalse);
      final bus = transportsOfSection(_overnight).single;
      expect(bus.coversDate(DateTime(2027, 3, 16)), isTrue);
      expect(bus.coversDate(DateTime(2027, 3, 17)), isTrue);
      expect(bus.coversDate(DateTime(2027, 3, 18)), isFalse);
    });

    test('只寫抵達日：算抵達那天', () {
      final t = transportsOfSection('- 船\n  - 抵達：2027-03-12 09:00\n').single;
      expect(t.coversDate(DateTime(2027, 3, 12)), isTrue);
      expect(t.coversDate(DateTime(2027, 3, 11)), isFalse);
    });

    test('時間文字：同一天只寫時間，不同天加日期，有時區附上簡稱', () {
      final bus = transportsOfSection(_overnight).single;
      final day = DateTime(2027, 3, 16);
      expect(transportTimeText(bus.departure!, viewing: day), '23:30');
      expect(transportTimeText(bus.arrival!, viewing: day), '3/17 06:10');
      final flight = transportsOfSection(_flight).single;
      expect(
        transportTimeText(flight.arrival!, viewing: DateTime(2027, 3, 12)),
        '12:50 JST',
      );
    });
  });

  group('collectTransports', () {
    test('依 schema 的交通區塊收集，只收有訂位的，依出發時間排', () {
      final a = note('- 3/12：機場 → 市區\n$_overnight$_flight');
      final all = collectTransports([a], schema);
      expect(all, hasLength(2));
      expect(
        transportsOnDay(
          all,
          DateTime(2027, 3, 12),
        ).map((t) => t.transport.name),
        ['長榮 BR198 桃園 → 成田'],
      );
      expect(transportsOnDay(all, DateTime(2027, 3, 17)), hasLength(1));
    });

    test('舊的 schema 沒寫 transport: true：標題有「交通」的區塊也算', () {
      final old = SchemaLoader().parse(
        File(
          'assets/schemas/trip_schema_v1.yml',
        ).readAsStringSync().replaceFirst('        transport: true\n', ''),
      );
      expect(old.itinerary.transportHeading, '🚇 交通安排');
      final n =
          SchemaParser(old).parse(
                filePath: '行程.md',
                content:
                    '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n- 早餐\n\n'
                    '## 🚇 交通安排\n\n$_flight',
              )
              as ItineraryNote;
      expect(collectTransports([n], old), hasLength(1));
    });

    test('每份檔案都寫的同一段只留一筆；訂位代號不一樣就都留', () {
      final a = note(_flight, 'a.md');
      final b = note(_flight.replaceAll('  - 座位：32A\n', ''), 'b.md');
      expect(uniqueTransports(collectTransports([a, b], schema)), hasLength(1));
      final c = note(_flight.replaceAll('ABC123', 'ZZZ999'), 'c.md');
      expect(uniqueTransports(collectTransports([a, c], schema)), hasLength(2));
    });
  });

  test('單日頁的其他區塊：有訂位的項目拿掉，一般文字留著；全是訂位就不列區塊', () {
    final n = note('- 3/12：機場 → 市區\n$_flight');
    final sections = daySections(n, schema, DateTime(2027, 3, 12));
    final shown = withoutBookedTransports(sections, schema);
    final transport = shown.single;
    expect(transport.text, '- 3/12：機場 → 市區');
    expect(transport.matched, '- 3/12：機場 → 市區');
    final only = note(_flight);
    expect(
      withoutBookedTransports(
        daySections(only, schema, DateTime(2027, 3, 12)),
        schema,
      ),
      isEmpty,
    );
    // 沒有寫到當天：區塊在「其他資訊」，訂位的項目一樣拿掉
    final other = withoutBookedTransports(
      daySections(note('- 3/20：搭車\n$_flight'), schema, DateTime(2027, 3, 20)),
      schema,
    ).single;
    expect(other.text, '- 3/20：搭車');
  });

  test('出示模式：交通卡片帶出訂位代號，過夜班次抵達日也列', () {
    final all = [
      for (final t in collectTransports([note('$_flight$_overnight')], schema))
        t.transport,
    ];
    List<ShowCard> cards(DateTime d) => buildShowCards(
      date: d,
      stays: const [],
      transports: all,
      places: const [],
      sections: const [],
    );
    final card = cards(DateTime(2027, 3, 12)).single;
    expect(card.kind, '交通');
    expect(card.title, '長榮 BR198 桃園 → 成田');
    expect(card.entries.map((e) => e.label), ['出發', '抵達', '訂位代號', '座位', '行李']);
    expect(card.entries[0].value, '08:30 桃園機場 T2');
    expect(card.entries[1].value, '12:50 JST 成田機場 T1');
    expect(card.entries[2].isCode, isTrue);
    expect(card.entries[2].value, 'ABC123');
    expect(cards(DateTime(2027, 3, 13)), isEmpty);
    expect(cards(DateTime(2027, 3, 17)).single.title, '夜行巴士');
  });

  group('SchemaLoader', () {
    String withTransportOn(String heading) =>
        File(
          'assets/schemas/trip_schema_v1.yml',
        ).readAsStringSync().replaceFirst(
          '"$heading"\n',
          '"$heading"\n        transport: true\n',
        );

    test('transport 要是 true 或 false、只能有一個、不能和別的種類並用', () {
      for (final bad in [
        withTransportOn('🛏️ 住宿'),
        withTransportOn('✅ 待辦事項'),
        withTransportOn('✈️ 航班資訊'),
        withTransportOn('🏨 住宿'),
      ]) {
        expect(() => SchemaLoader().parse(bad), throwsFormatException);
      }
    });
  });

  testWidgets('單日頁卡片：出發抵達、訂位代號、座位、行李；不是這天的日期會標出來', (tester) async {
    final all = collectTransports([note(_overnight + _flight)], schema);
    Future<void> pump(DateTime d) => tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          home: Scaffold(
            body: DayTransportBox(date: d, transports: transportsOnDay(all, d)),
          ),
        ),
      ),
    );
    await pump(DateTime(2027, 3, 12));
    expect(find.text('今天的交通'), findsOneWidget);
    expect(find.text('長榮 BR198 桃園 → 成田'), findsOneWidget);
    expect(find.text('出發 08:30 桃園機場 T2'), findsOneWidget);
    expect(find.text('抵達 12:50 JST 成田機場 T1'), findsOneWidget);
    expect(find.text('訂位代號 ABC123'), findsOneWidget);
    expect(find.text('座位 32A'), findsOneWidget);
    expect(find.text('行李 托運 23 公斤'), findsOneWidget);
    expect(find.text('提前三小時到'), findsOneWidget);

    await pump(DateTime(2027, 3, 17));
    expect(find.text('出發 3/16 23:30 東京站'), findsOneWidget);
    expect(find.text('抵達 06:10 京都站'), findsOneWidget);

    await pump(DateTime(2027, 3, 20));
    expect(find.byKey(const Key('day-transport-box')), findsNothing);
  });
}

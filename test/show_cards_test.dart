import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/show_cards.dart';
import 'package:vault_trip/services/schema/stay_list.dart';

void main() {
  final date = DateTime(2027, 3, 12);

  test('住宿：名稱、地址、訂房代碼；今晚沒住又不是退房日就不列', () {
    final cards = buildShowCards(
      date: date,
      stays: [
        Stay(
          name: '甲旅店',
          checkIn: DateTime(2027, 3, 12),
          checkOut: DateTime(2027, 3, 14),
          address: '東京 1-2-3',
          confirmation: 'AB12',
        ),
        Stay(
          name: '乙旅店',
          checkIn: DateTime(2027, 3, 20),
          checkOut: DateTime(2027, 3, 22),
        ),
      ],
      places: const [],
      sections: const [],
    );
    expect(cards, hasLength(1));
    expect(cards.single.title, '甲旅店');
    expect(cards.single.entries.map((e) => e.value), ['東京 1-2-3', 'AB12']);
    expect(cards.single.entries.last.isCode, isTrue);
  });

  test('航班：只取標題像航班、且寫到當天的項目，去掉項目符號', () {
    final cards = buildShowCards(
      date: date,
      stays: const [],
      places: const [],
      sections: const [
        DaySection('✈️ 航班資訊', '', '- 去程：3/12 08:30 TPE → NRT（CI100）'),
        DaySection('🚇 交通安排', '', '- 3/12：成田機場 → 淺草'),
        DaySection('✈️ 航班資訊', '', null),
      ],
    );
    expect(cards, hasLength(1));
    expect(cards.single.kind, '航班');
    expect(cards.single.entries.single.value, '去程：3/12 08:30 TPE → NRT（CI100）');
  });

  test('什麼都沒有就是空清單', () {
    expect(
      buildShowCards(
        date: date,
        stays: const [],
        places: const [],
        sections: const [],
      ),
      isEmpty,
    );
  });
}

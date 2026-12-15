import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/schema/stay_list.dart';

void main() {
  group('staysOfSection', () {
    test('名稱、欄位、不認得的子項目', () {
      final stays = staysOfSection(
        '- [[景點-東京#示範飯店|示範飯店]]\n'
        '  - 入住：2027-03-12 15:00\n'
        '  - 退房：2027-03-15\n'
        '  - 地址：東京\n'
        '  - 預約代碼：ABC\n'
        '  - 取消期限：2027-03-10 18:00 日本時間\n'
        '  - 含早餐\n'
        '- 第二間\n',
      );
      expect(stays, hasLength(2));
      final s = stays.first;
      expect(s.name, '示範飯店');
      expect(s.checkIn, DateTime(2027, 3, 12, 15));
      expect(s.checkInHasTime, isTrue);
      expect(s.checkOut, DateTime(2027, 3, 15));
      expect(s.checkOutHasTime, isFalse);
      expect(s.address, '東京');
      expect(s.confirmation, 'ABC');
      expect(s.cancelBy, DateTime(2027, 3, 10, 18));
      expect(s.cancelZone, 'Asia/Tokyo');
      expect(s.notes, ['含早餐']);
      expect(stays.last.checkIn, isNull);
      expect(stays.last.coversNight(DateTime(2027, 3, 12)), isFalse);
    });

    test('不存在的日期、壞掉的時間不算', () {
      final s = staysOfSection(
        '- A\n  - 入住：2027-02-30\n  - 退房：2027-03-01 25:00\n',
      ).single;
      expect(s.checkIn, isNull);
      expect(s.checkOut, isNull);
    });

    test('沒有退房日只算入住那一晚；取消提醒沒寫時間是前一天 09:00', () {
      final s = staysOfSection(
        '- A\n  - 入住：2027-03-12\n  - 取消期限：2027-03-10\n',
      ).single;
      expect(s.coversNight(DateTime(2027, 3, 12, 20)), isTrue);
      expect(s.coversNight(DateTime(2027, 3, 13)), isFalse);
      expect(s.cancelReminder, DateTime(2027, 3, 9, 9));
    });
  });

  group('linesMentioning', () {
    const body = '- 3/12：成田 → 淺草\n  - 京成電鐵\n- 13/12：不是這天\n- 2027-03-14 回程\n';
    test('只挑寫到那天的項目，連子項目；數字前後不能接數字', () {
      expect(
        linesMentioning(body, DateTime(2027, 3, 12)),
        '- 3/12：成田 → 淺草\n  - 京成電鐵',
      );
      expect(linesMentioning(body, DateTime(2027, 3, 14)), '- 2027-03-14 回程');
      expect(linesMentioning(body, DateTime(2027, 3, 13)), isNull);
    });
  });
}

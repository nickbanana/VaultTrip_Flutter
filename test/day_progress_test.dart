import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/itinerary/day_progress.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/transport_list.dart';

import 'support/route_fixture.dart';

int _minutes(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

DayProgress Function(String) _day(
  String content, {
  Set<int> departures = const {},
}) =>
    (now) => dayProgress(
      route: routeOf(content),
      body: DayBody.parse(content),
      nowMinutes: _minutes(now),
      departures: departures,
    );

/// `甲→乙 0.5`；沒有紅點是 `-`
String _dot(DayProgress p) {
  final dot = p.dot;
  if (dot == null) return '-';
  return '${dot.from.place.name}→${dot.to.place.name} '
      '${double.parse(dot.fraction.toStringAsFixed(3))}';
}

void main() {
  test('沒有車程', () {
    final at = _day('- 09:00-10:00 [[P#甲]]\n- 12:00-13:00 [[P#乙]]');
    expect(at('08:59').phase, DayPhase.beforeFirst);
    expect(at('08:59').minutesLeft, 1);
    expect(at('08:59').dot, isNull);
    expect(at('09:00').phase, DayPhase.atStop);
    expect(at('09:00').next!.place.name, '乙');
    expect(_dot(at('09:00')), '甲→乙 0.0');
    expect(at('10:00').phase, DayPhase.free);
    expect(at('10:00').minutesLeft, 120);
    expect(at('10:00').flowing, isFalse);
    expect(at('11:29').phase, DayPhase.free);
    expect(at('11:30').phase, DayPhase.heading);
    expect(_dot(at('11:30')), '甲→乙 0.0');
    expect(at('11:30').flowing, isTrue);
    expect(_dot(at('11:45')), '甲→乙 0.5');
    expect(at('11:45').minutesLeft, 15);
    expect(at('12:00').phase, DayPhase.atStop);
    expect(_dot(at('12:00')), '乙→乙 0.0');
    expect(at('12:00').flowing, isFalse);
    expect(at('12:59').phase, DayPhase.atStop);
    expect(at('13:00').phase, DayPhase.done);
    expect(_dot(at('13:00')), '乙→乙 0.0');
  });

  test('有車程：開車前 30 分鐘提醒，依車程時間移動', () {
    final at = _day(
      '- 09:00-10:00 [[P#甲]]\n- 10:30-11:00 搭地鐵\n- 12:00 [[P#乙]]',
    );
    expect(at('09:59').phase, DayPhase.atStop);
    expect(at('10:00').phase, DayPhase.rideSoon);
    expect(at('10:00').minutesLeft, 30);
    expect(at('10:00').item, 1);
    expect(_dot(at('10:00')), '甲→乙 0.0');
    expect(at('10:00').flowing, isTrue);
    expect(at('10:45').phase, DayPhase.riding);
    expect(at('10:45').itemEnd, _minutes('11:00'));
    expect(_dot(at('10:45')), '甲→乙 0.5');
    expect(at('11:15').phase, DayPhase.free);
    expect(_dot(at('11:15')), '甲→乙 1.0');
    expect(at('11:45').phase, DayPhase.heading);
    expect(at('11:45').flowing, isFalse, reason: '已經到了，不再流動');
  });

  test('還在景點裡也提醒快開車了', () {
    final at = _day(
      '- 09:00-10:30 [[P#甲]]\n- 10:30-11:00 搭地鐵\n- 12:00 [[P#乙]]',
    );
    expect(at('10:15').phase, DayPhase.rideSoon);
    expect(at('10:15').minutesLeft, 15);
  });

  test('兩段車程一路移動', () {
    final at = _day(
      '- 09:00-10:00 [[P#甲]]\n- 10:00-10:30 搭公車\n'
      '- 11:00-11:30 搭地鐵\n- 12:00 [[P#乙]]',
    );
    expect(at('10:45').phase, DayPhase.rideSoon);
    expect(at('10:45').item, 2);
    expect(_dot(at('10:45')), '甲→乙 0.5');
  });

  test('車程畫得比下一站開始還晚：在下一站開始時到', () {
    final at = _day('- 09:00 [[P#甲]]\n- 11:45 搭公車\n- 12:00 [[P#乙]]');
    expect(_dot(at('11:55')), '甲→乙 0.667');
    expect(_dot(at('12:00')), '乙→乙 0.0');
  });

  test('中間有午餐：busy，結束後才移動', () {
    final at = _day('- 09:00-10:00 [[P#甲]]\n- 11:00-11:50 午餐\n- 12:00 [[P#乙]]');
    expect(at('11:45').phase, DayPhase.busy);
    expect(at('11:45').item, 1);
    expect(at('11:45').next!.place.name, '乙');
    expect(_dot(at('11:45')), '甲→乙 0.0');
    expect(at('11:45').flowing, isFalse);
    expect(at('11:55').phase, DayPhase.heading);
    expect(_dot(at('11:55')), '甲→乙 0.5');
  });

  test('上一站結束得晚：從結束開始移動', () {
    final at = _day('- 09:00-11:50 [[P#甲]]\n- 12:00 [[P#乙]]');
    expect(at('11:45').phase, DayPhase.atStop);
    expect(_dot(at('11:45')), '甲→乙 0.0');
    expect(_dot(at('11:55')), '甲→乙 0.5');
  });

  test('重疊：以較晚開始的為準', () {
    final at = _day('- 09:00-12:00 [[P#甲]]\n- 11:00-11:30 [[P#乙]]');
    expect(_dot(at('10:59')), '甲→乙 0.0');
    expect(_dot(at('11:00')), '乙→乙 0.0');
  });

  test('沒寫結束當 30 分鐘；跨午夜到 24:00', () {
    final at = _day('- 09:00 [[P#甲]]\n- 23:00-01:00 [[P#乙]]');
    expect(at('09:29').phase, DayPhase.atStop);
    expect(at('09:30').phase, DayPhase.free);
    expect(at('23:59').phase, DayPhase.atStop);
  });

  test('搭飛機沒有前一站：只有狀態，沒有紅點也不流動', () {
    final at = _day('- 08:30-12:50 搭 CI100\n- 14:30 [[P#甲]]');
    expect(at('08:10').phase, DayPhase.rideSoon);
    expect(at('08:10').flowing, isFalse);
    expect(at('10:00').phase, DayPhase.riding);
    expect(at('10:00').itemEnd, _minutes('12:50'));
    expect(at('10:00').dot, isNull);
    expect(at('10:00').flowing, isFalse);
  });

  test('最後一站之後還有項目：upcoming，紅點留在最後一站', () {
    final at = _day('- 09:00 [[P#甲]]\n- 17:00-18:00 搭 CI101');
    expect(at('12:00').phase, DayPhase.upcoming);
    expect(at('12:00').item, 1);
    expect(at('12:00').minutesLeft, 300);
    expect(at('16:45').phase, DayPhase.rideSoon);
    expect(at('17:30').phase, DayPhase.riding);
    expect(_dot(at('17:30')), '甲→甲 0.0');
    expect(at('18:00').phase, DayPhase.done);
  });

  test('缺座標的下一站算倒數，紅點不往那裡走', () {
    final at = _day(
      '- 09:00-10:00 [[P#甲]]\n- 11:00-11:50 [[P#缺]]\n- 12:00 [[P#乙]]',
    );
    expect(at('10:45').phase, DayPhase.heading);
    expect(at('10:45').next!.place.name, '缺');
    expect(_dot(at('10:45')), '甲→乙 0.0');
    expect(at('10:45').flowing, isFalse);
    expect(at('11:10').phase, DayPhase.atStop);
    expect(at('11:10').here!.place.name, '缺');
    expect(_dot(at('11:55')), '甲→乙 0.5');
  });

  test('改晚一小時：紅點回到上一站', () {
    expect(
      _dot(_day('- 09:00-10:00 [[P#甲]]\n- 12:00 [[P#乙]]')('11:45')),
      '甲→乙 0.5',
    );
    final later = _day('- 09:00-10:00 [[P#甲]]\n- 13:00 [[P#乙]]')('11:45');
    expect(_dot(later), '甲→乙 0.0');
    expect(later.phase, DayPhase.free);
  });

  test('一個項目三站：進行中在第一站，結束後從第三站出發', () {
    final at = _day(
      '- 09:00-10:00 散步\n  - [[P#甲]]\n  - [[P#乙]]\n  - [[P#丙]]\n'
      '- 12:00 [[P#甲]]',
    );
    expect(at('09:30').here!.place.name, '甲');
    expect(at('09:30').dot!.from.place.name, '甲');
    expect(_dot(at('11:45')), '丙→甲 0.5');
  });

  test('車程本身連到目的地：開車才從上一站出發，結束時才到', () {
    final at = _day(
      '- 09:00-10:00 [[P#甲]]\n- 11:00-11:30 搭地鐵到 [[P#乙]]\n'
      '- 11:30-13:00 [[P#乙]]',
    );
    expect(at('10:15').nextAt, _minutes('11:30'));
    expect(_dot(at('10:59')), '甲→乙 0.0');
    expect(at('11:15').phase, DayPhase.riding);
    expect(_dot(at('11:15')), '甲→乙 0.5');
    expect(at('11:30').phase, DayPhase.atStop);
    expect(_dot(at('11:30')), '乙→乙 0.0');
  });

  test('車程寫了起點與終點：從起點移動到終點', () {
    final at = _day('- 09:00 [[P#丙]]\n- 11:00-12:00 [[P#甲]] → [[P#乙]]');
    expect(at('11:30').phase, DayPhase.riding);
    expect(_dot(at('11:30')), '甲→乙 0.5');
    expect(_dot(at('12:00')), '乙→乙 0.0');
  });

  test('車程去的是缺座標的景點：紅點不往再下一站走', () {
    final at = _day(
      '- 09:00-10:00 [[P#甲]]\n- 10:30-11:00 搭地鐵到 [[P#缺]]\n- 14:00 [[P#乙]]',
    );
    expect(at('10:20').phase, DayPhase.rideSoon);
    expect(at('10:20').flowing, isFalse);
    expect(at('10:45').phase, DayPhase.riding);
    expect(at('10:45').flowing, isFalse);
    expect(_dot(at('10:45')), '甲→乙 0.0');
    expect(_dot(at('12:00')), '甲→乙 0.0');
    expect(_dot(at('13:45')), '甲→乙 0.5');
  });

  test('缺座標的景點前後都有車程：只有離開它的那一段會移動', () {
    final at = _day(
      '- 09:00-10:00 [[P#甲]]\n- 10:30-11:00 搭地鐵\n- 11:00-12:00 [[P#缺]]\n'
      '- 12:30-13:00 搭公車\n- 14:00 [[P#乙]]',
    );
    expect(at('10:45').flowing, isFalse);
    expect(_dot(at('11:30')), '甲→乙 0.0');
    expect(at('12:10').flowing, isTrue);
    expect(_dot(at('12:45')), '甲→乙 0.5');
  });

  test('整天沒有時間：untimed；空的一天也是', () {
    expect(_day('- [[P#甲]]\n- [[P#乙]]')('12:00').phase, DayPhase.untimed);
    expect(_day('- [[P#甲]]')('12:00').dot, isNull);
    expect(_day('')('12:00').phase, DayPhase.untimed);
  });

  test('有時間但沒有連景點：仍有狀態', () {
    final at = _day('- 09:00-10:00 早餐\n- 12:00 午餐');
    expect(at('08:00').phase, DayPhase.upcoming);
    expect(at('09:30').phase, DayPhase.busy);
    expect(at('09:30').next, isNull);
  });

  test('isRide：搭、→、出發時間相同；「搭配午餐」不算車程', () {
    for (final (text, ride) in [
      ('搭成田特快到機場', true),
      ('搭 CI100', true),
      ('**搭**公車', true),
      ('淺草 → 上野', true),
      ('搭配午餐', false),
      ('搭檔見面', false),
      ('搭訕', false),
      ('搭話', false),
      ('午餐', false),
      ('晚上搭車回飯店', false),
    ]) {
      expect(isRide(text, 600, const {}), ride, reason: text);
    }
    expect(isRide('成田特快', 600, const {600}), isTrue);
    expect(isRide('成田特快', 601, const {600}), isFalse);
  });

  test('departureMinutesOn：只取當天、有寫時間的出發', () {
    Transport t(DateTime at, {bool hasTime = true}) => Transport(
      name: 'x',
      departure: TransportPoint(at: at, hasTime: hasTime),
    );
    expect(
      departureMinutesOn(DateTime(2027, 3, 14), [
        t(DateTime(2027, 3, 14, 14, 30)),
        t(DateTime(2027, 3, 15, 9)),
        t(DateTime(2027, 3, 14), hasTime: false),
        const Transport(name: 'y'),
      ]),
      {14 * 60 + 30},
    );
  });
}

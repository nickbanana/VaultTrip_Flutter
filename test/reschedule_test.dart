import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

late final VaultSchema _schema;

const _section = '📋 行程概要';
const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

String _dayHeader(int month, int day, {int year = 2027}) {
  final date = DateTime(year, month, day);
  final m = month.toString().padLeft(2, '0');
  final d = day.toString().padLeft(2, '0');
  return '### 📆 $year/$m/$d（${_weekdays[date.weekday - 1]}）';
}

DayRef _refOf(String content, int dayIndex) {
  final note =
      SchemaParser(_schema).parse(filePath: 'trip.md', content: content)
          as ItineraryNote;
  final items = (note.data[_section] as List).cast<Map<String, dynamic>>();
  return locateDayAt(
    content: content,
    schema: _schema,
    section: _section,
    items: items,
    index: dayIndex,
  )!;
}

void main() {
  setUpAll(() {
    _schema = SchemaLoader().parse(
      File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
    );
  });

  final baseNote =
      '''
# 行程

## $_section

${_dayHeader(3, 12)}

- 10:00-11:00 甲
  - 說明
  - 備案 12:00 乙
  - 花費：500 丙
- 14:00 丁

${_dayHeader(3, 13)}

- 09:00 早
- 12:00 午
- 住宿

## ✅ 待辦事項

- [ ] 買票 📅 2027-03-12
- [ ] 出門：甲 #出門 📅 2027-03-12 ⏰ 2027-03-12 09:30 JST
  - 帶傘
- [ ] 換錢

## 📎 備註

原封不動的備註
''';

  test('同檔：整段移到目標時間之間，提醒在原位置改日期，其他區塊逐字不變', () {
    final moved = moveUnitInFile(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 0,
        date: DateTime(2027, 3, 12),
      ),
      target: _refOf(baseNote, 1),
      targetDate: DateTime(2027, 3, 13),
    );
    expect(moved, '''
# 行程

## $_section

${_dayHeader(3, 12)}

- 14:00 丁

${_dayHeader(3, 13)}

- 09:00 早
- 10:00-11:00 甲
  - 說明
  - 備案 12:00 乙
  - 花費：500 丙
- 12:00 午
- 住宿

## ✅ 待辦事項

- [ ] 買票 📅 2027-03-12
- [ ] 出門：甲 #出門 📅 2027-03-13 ⏰ 2027-03-13 09:30 JST
  - 帶傘
- [ ] 換錢

## 📎 備註

原封不動的備註
''');
  });

  test('同檔往前移：兩段位移互不影響', () {
    final moved = moveUnitInFile(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 1),
        index: 1,
        date: DateTime(2027, 3, 13),
      ),
      target: _refOf(baseNote, 0),
      targetDate: DateTime(2027, 3, 12),
    );
    final days = findDayBlocks(moved, _schema);
    expect(
      dayBodyOf(days[0]).trim(),
      '- 10:00-11:00 甲\n  - 說明\n  - 備案 12:00 乙\n  - 花費：500 丙\n- 12:00 午\n- 14:00 丁',
    );
    expect(dayBodyOf(days[1]).trim(), '- 09:00 早\n- 住宿');
  });

  test('跨檔：來源提醒消失，目標待辦區塊最後多一筆已改日期的（含子項目）', () {
    final target =
        '''
# 加碼

## $_section

${_dayHeader(3, 16)}

- 09:00 早
- 12:00 午

## ✅ 待辦事項

- [ ] 先有的待辦
''';
    final taken = takeUnit(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 0,
        date: DateTime(2027, 3, 12),
      ),
      departureTo: DateTime(2027, 3, 16),
    );
    expect(taken.content, isNot(contains('出門：甲')));
    expect(taken.content, isNot(contains('帶傘')));
    expect(taken.unit.departure, [
      '- [ ] 出門：甲 #出門 📅 2027-03-16 ⏰ 2027-03-16 09:30 JST',
      '  - 帶傘',
    ]);

    final updatedTarget = putUnit(
      content: target,
      schema: _schema,
      day: _refOf(target, 0),
      unit: taken.unit,
    );
    expect(updatedTarget, '''
# 加碼

## $_section

${_dayHeader(3, 16)}

- 09:00 早
- 10:00-11:00 甲
  - 說明
  - 備案 12:00 乙
  - 花費：500 丙
- 12:00 午

## ✅ 待辦事項

- [ ] 先有的待辦
- [ ] 出門：甲 #出門 📅 2027-03-16 ⏰ 2027-03-16 09:30 JST
  - 帶傘
''');
  });

  test('跨檔：目標沒有待辦區塊時自動建立', () {
    final target =
        '''
# 加碼

## $_section

${_dayHeader(3, 16)}

- 09:00 早

## 📎 備註

備註
''';
    final taken = takeUnit(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 0,
        date: DateTime(2027, 3, 12),
      ),
      departureTo: DateTime(2027, 3, 16),
    );
    final updatedTarget = putUnit(
      content: target,
      schema: _schema,
      day: _refOf(target, 0),
      unit: taken.unit,
    );
    expect(updatedTarget, contains('## ✅ 待辦事項'));
    expect(
      updatedTarget,
      contains('- [ ] 出門：甲 #出門 📅 2027-03-16 ⏰ 2027-03-16 09:30 JST\n  - 帶傘'),
    );
  });

  test('不保留時間：拿掉行首時間放最後，提醒刪除', () {
    final moved = moveUnitInFile(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 0,
        date: DateTime(2027, 3, 12),
      ),
      target: _refOf(baseNote, 1),
      targetDate: DateTime(2027, 3, 13),
      keepTime: false,
    );
    final days = findDayBlocks(moved, _schema);
    expect(
      dayBodyOf(days[1]).trim(),
      '- 09:00 早\n- 12:00 午\n- 住宿\n- 甲\n  - 說明\n  - 備案 12:00 乙\n  - 花費：500 丙',
    );
    expect(moved, isNot(contains('出門：甲')));
    expect(moved, isNot(contains('帶傘')));
  });

  test('CRLF：兩個檔案都是 CRLF 時，結果沒有單獨的 LF', () {
    final src = baseNote.replaceAll('\n', '\r\n');
    final dst =
        '# 加碼\r\n\r\n## $_section\r\n\r\n${_dayHeader(3, 16)}\r\n\r\n- 09:00 早\r\n';
    final taken = takeUnit(
      content: src,
      schema: _schema,
      source: UnitRef(
        day: _refOf(src, 0),
        index: 0,
        date: DateTime(2027, 3, 12),
      ),
      departureTo: DateTime(2027, 3, 16),
    );
    final put = putUnit(
      content: dst,
      schema: _schema,
      day: _refOf(dst, 0),
      unit: taken.unit,
    );
    expect(RegExp(r'(?<!\r)\n').hasMatch(taken.content), isFalse);
    expect(RegExp(r'(?<!\r)\n').hasMatch(put), isFalse);
  });

  test('空的一天：目標只有標題 → 標題、空行、項目', () {
    final target = '## $_section\n\n${_dayHeader(3, 16)}\n';
    final taken = takeUnit(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 4,
        date: DateTime(2027, 3, 12),
      ),
    );
    final put = putUnit(
      content: target,
      schema: _schema,
      day: _refOf(target, 0),
      unit: taken.unit,
    );
    expect(put, '## $_section\n\n${_dayHeader(3, 16)}\n\n- 14:00 丁\n');
  });

  test('有方案的目標：項目在最上層、縮排 0，方案數不變', () {
    final target =
        '''
## $_section

${_dayHeader(3, 16)}

- Plan A：晴
  - 09:00 戶外
- Plan B：雨
  - 09:00 室內
''';
    final taken = takeUnit(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 4,
        date: DateTime(2027, 3, 12),
      ),
    );
    final put = putUnit(
      content: target,
      schema: _schema,
      day: _refOf(target, 0),
      unit: taken.unit,
    );
    final body = DayBody.parse(dayBodyOf(findDayBlocks(put, _schema).single));
    expect(body.plansOf()!.plans, hasLength(2));
    expect(body.blocks.last.lines.single, '- 14:00 丁');
    expect(body.blocks.last.indent, '');
  });

  test('來源在 Plan A 底下：移出後是最上層，其他方案內容不變', () {
    final src =
        '''
## $_section

${_dayHeader(3, 12)}

- Plan A：晴
  - 10:00 甲
    - 說明
- Plan B：雨
  - 10:00 室內

${_dayHeader(3, 13)}

- 09:00 早
''';
    final moved = moveUnitInFile(
      content: src,
      schema: _schema,
      source: UnitRef(
        day: _refOf(src, 0),
        index: 1,
        date: DateTime(2027, 3, 12),
      ),
      target: _refOf(src, 1),
      targetDate: DateTime(2027, 3, 13),
    );
    final days = findDayBlocks(moved, _schema);
    expect(dayBodyOf(days[0]).trim(), '- Plan A：晴\n- Plan B：雨\n  - 10:00 室內');
    expect(dayBodyOf(days[1]).trim(), '- 09:00 早\n- 10:00 甲\n  - 說明');
  });

  test('summarizeUnit：detailCount、expenseCount 與出門提醒', () {
    final summary = summarizeUnit(
      content: baseNote,
      schema: _schema,
      source: UnitRef(
        day: _refOf(baseNote, 0),
        index: 0,
        date: DateTime(2027, 3, 12),
      ),
    );
    expect(summary.title, '甲');
    expect(summary.time?.start.minutes, 10 * 60);
    expect(summary.detailCount, 2);
    expect(summary.expenseCount, 1);
    expect(summary.departure, isNotNull);
    expect(summary.unmatchedDeparture, isFalse);
  });

  test('目標那天已不存在 → DayNotFoundException', () {
    const missing = DayRef(
      section: _section,
      raw: '### 📆 2027/03/99（一）',
      occurrence: 0,
    );
    expect(
      () => moveUnitInFile(
        content: baseNote,
        schema: _schema,
        source: UnitRef(
          day: _refOf(baseNote, 0),
          index: 0,
          date: DateTime(2027, 3, 12),
        ),
        target: missing,
        targetDate: DateTime(2027, 3, 13),
      ),
      throwsA(isA<DayNotFoundException>()),
    );
    expect(
      () => putUnit(
        content: baseNote,
        schema: _schema,
        day: missing,
        unit: const TakenUnit(lines: ['- 14:00 丁']),
      ),
      throwsA(isA<DayNotFoundException>()),
    );
  });
}

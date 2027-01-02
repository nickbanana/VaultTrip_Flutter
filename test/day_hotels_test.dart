import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_hotels.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

import 'support/fakes.dart';

/// `起點 / 終點`，[day] 是 2027 年 3 月的幾號
String _on(int day, String stays, List<String> places) {
  final parser = SchemaParser(builtInSchema);
  final list =
      parser.parse(
            filePath: '景點-P.md',
            content:
                '## 🏨 住宿\n\n${[for (final p in places) '### $p\n\n- 備註：\n'].join('\n')}',
          )
          as LocationNote;
  final trip =
      parser.parse(
            filePath: '行程-T.md',
            content:
                '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n\n- 早餐\n\n## 🛏️ 住宿\n\n$stays',
          )
          as ItineraryNote;
  final notes = [list, trip];
  final found = hotelsOfDay(
    date: DateTime(2027, 3, day),
    stays: collectStays([trip], builtInSchema),
    listed: listedPlacesOf(list, builtInSchema),
    lookup: buildPlaceLookup(
      notes: notes,
      schema: builtInSchema,
      index: VaultLinkIndex(filePaths: ['景點-P.md', '行程-T.md']),
    ),
  );
  String names(List<ListedPlace> l) => l.map((p) => p.name).join('+');
  return '${names(found.starts)} / ${names(found.ends)}';
}

String _stay(String name, int from, int to) =>
    '- $name\n  - 入住：2027-03-$from\n  - 退房：2027-03-$to\n';

void main() {
  test('昨晚與今晚：第一天、連住、換飯店、最後一天', () {
    final stays = _stay('甲', 12, 14) + _stay('乙', 14, 15);
    const places = ['甲', '乙'];
    expect(_on(12, stays, places), ' / 甲');
    expect(_on(13, stays, places), '甲 / 甲');
    expect(_on(14, stays, places), '甲 / 乙');
    expect(_on(15, stays, places), '乙 / ');
    expect(_on(16, stays, places), ' / ');
  });

  test('名稱是連結就用連結；備註裡的連結不算', () {
    expect(_on(12, _stay('[[景點-P#乙|今晚的飯店]]', 12, 13), ['甲', '乙']), ' / 乙');
    expect(_on(12, '${_stay('丙', 12, 13)}  - 走路到 [[景點-P#甲]]\n', ['甲']), ' / ');
  });

  test('比對名稱忽略括號，先看整個名稱；同名或對不到就沒有', () {
    expect(_on(12, _stay('甲（含早餐，已預約）', 12, 13), ['甲']), ' / 甲');
    expect(_on(12, _stay('甲', 12, 13), ['甲 (Hotel)']), ' / 甲 (Hotel)');
    expect(_on(12, _stay('甲（別館）', 12, 13), ['甲（本館）', '甲（別館）']), ' / 甲（別館）');
    expect(_on(12, _stay('甲', 12, 13), ['甲（本館）', '甲（別館）']), ' / ');
    expect(_on(12, _stay('甲飯店', 12, 13), ['甲']), ' / ');
  });

  test('同一晚好幾筆：不同間都列，同一間只算一次', () {
    expect(
      _on(12, _stay('甲', 12, 13) + _stay('乙', 12, 14), ['甲', '乙']),
      ' / 甲+乙',
    );
    expect(
      _on(12, _stay('甲', 12, 13) + _stay('甲（含早餐）', 12, 14), ['甲']),
      ' / 甲',
    );
  });
}

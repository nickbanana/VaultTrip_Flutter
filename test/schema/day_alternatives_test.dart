import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';

void main() {
  const day =
      '- 12:55-15:19 踊り子 58 號\n'
      '  - 稻取發車\n'
      '  - 備案 13:24-15:49 踊り子 6 號\n'
      '    - 熱川 13:33 發\n'
      '  - 備案：14:36-16:49 サフィール 2 號\n'
      '\n'
      '- 18:00 晚餐\n';

  test('直接子項目裡以「備案」開頭的行是備案，拆出時間與名稱', () {
    final body = DayBody.parse(day);
    final alternatives = body.alternativesOf(0);
    expect(alternatives.map((a) => a.title), ['踊り子 6 號', 'サフィール 2 號']);
    expect(alternatives.map((a) => '${a.time?.start}'), ['13:24', '14:36']);
    expect(alternatives.map((a) => a.index), [2, 4]);
  });

  test('「備案班次」、更深層的備案、沒有備案的項目都不算', () {
    final body = DayBody.parse(
      '- 備案班次（熱川發）\n'
      '  - 備案班次如下\n'
      '  - 說明\n'
      '    - 備案 13:00 深一層\n',
    );
    expect(body.alternativesOf(0), isEmpty);
  });

  test('沒有時間的備案', () {
    final body = DayBody.parse('- 10:00 出發\n  - 備案 B（睡晚了）\n');
    final alternative = body.alternativesOf(0).single;
    expect(alternative.time, isNull);
    expect(alternative.title, 'B（睡晚了）');
  });

  test('備案不上時間軸', () {
    expect(timelineEventsOf(DayBody.parse(day)).length, 2);
  });

  test('改用備案：和主項目對調，說明跟著各自的班次走', () {
    final body = DayBody.parse(day);
    final swapped = body.useAlternative(0, 2);
    expect(
      swapped.toText(),
      '- 13:24-15:49 踊り子 6 號\n'
      '  - 熱川 13:33 發\n'
      '  - 備案 12:55-15:19 踊り子 58 號\n'
      '    - 稻取發車\n'
      '  - 備案：14:36-16:49 サフィール 2 號\n'
      '\n'
      '- 18:00 晚餐\n',
    );
    // 再改回來就是原本的內容
    expect(swapped.useAlternative(0, 2).toText(), day);
  });

  test('改用最後一個備案時，項目後面的空行留在原位', () {
    final swapped = DayBody.parse(day).useAlternative(0, 4);
    expect(
      swapped.toText(),
      endsWith(
        '踊り子 6 號\n    - 熱川 13:33 發\n'
        '  - 備案 12:55-15:19 踊り子 58 號\n    - 稻取發車\n\n- 18:00 晚餐\n',
      ),
    );
    expect(swapped.toText(), startsWith('- 14:36-16:49 サフィール 2 號\n'));
  });
}

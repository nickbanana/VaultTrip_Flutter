import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/reminders/reminder_payload.dart';

void main() {
  final at = DateTime(2025, 10, 16, 8, 30);

  test('編碼後可以解回路徑與時間', () {
    final p = decodeReminderPayload(encodeReminderPayload('/v/東京.md', at))!;
    expect(p.path, '/v/東京.md');
    expect(p.at, at);
  });

  test('解不開的 payload 回 null', () {
    for (final bad in [null, '', 'abc', '[]', '{"p":1}', '{"p":"a.md"}']) {
      expect(decodeReminderPayload(bad), isNull, reason: '$bad');
    }
  });

  test('待發通知還原成提醒；payload 壞掉的回 null', () {
    final r = reminderFromPending(
      id: 7,
      title: '買票',
      body: '東京',
      payload: encodeReminderPayload('a.md', at),
    )!;
    expect(r.id, 7);
    expect(r.at, at);
    expect(r.title, '買票');
    expect(r.body, '東京');
    expect(r.payload, 'a.md');
    expect(
      reminderFromPending(id: 1, title: null, body: null, payload: 'x'),
      isNull,
    );
  });
}

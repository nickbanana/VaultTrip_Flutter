import 'dart:convert';

import 'reminder_plan.dart';

/// 通知的 payload：點通知要開的行程筆記路徑，加上排程的當地時間。
/// 系統端的待發通知只回傳 id／標題／內文／payload，時間存在 payload 裡，
/// 對帳才比對得出「時間變了」。
String encodeReminderPayload(String path, DateTime at, {String? zone}) =>
    jsonEncode({'p': path, 'a': at.toIso8601String(), 'z': ?zone});

/// 解不開（不是這個 app 排的，或格式壞了）回 null
({String path, DateTime at, String? zone})? decodeReminderPayload(
  String? payload,
) {
  if (payload == null) return null;
  try {
    final json = jsonDecode(payload);
    if (json is! Map) return null;
    final path = json['p'];
    final at = DateTime.tryParse('${json['a']}');
    if (path is! String || at == null) return null;
    final zone = json['z'];
    return (path: path, at: at, zone: zone is String ? zone : null);
  } on FormatException {
    return null;
  }
}

/// 系統端回報的待發通知 → [PlannedReminder]。payload 解不開的回 null（交給呼叫端取消）。
PlannedReminder? reminderFromPending({
  required int id,
  required String? title,
  required String? body,
  required String? payload,
}) {
  final p = decodeReminderPayload(payload);
  if (p == null) return null;
  return PlannedReminder(
    id: id,
    at: p.at,
    zone: p.zone,
    title: title ?? '',
    body: body ?? '',
    payload: p.path,
  );
}

import '../itinerary/note_stays.dart';
import '../itinerary/note_todos.dart';
import 'reminder_time.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';

/// 一則該排程的提醒。[at] 是沒有時區的時間，[zone] 是它所屬的時區（IANA 代碼）；
/// [zone] 是 null 就跟著手機當下的時區。
class PlannedReminder {
  /// 穩定的 31 位元編號：同一筆待辦的同一個提醒時間永遠得到同一個編號
  final int id;
  final DateTime at;
  final String? zone;
  final String title;
  final String body;

  /// 點通知時要開啟的行程筆記路徑
  final String payload;

  const PlannedReminder({
    required this.id,
    required this.at,
    this.zone,
    required this.title,
    required this.body,
    required this.payload,
  });

  @override
  bool operator ==(Object other) =>
      other is PlannedReminder &&
      other.id == id &&
      other.at == at &&
      other.zone == zone &&
      other.title == title &&
      other.body == body &&
      other.payload == payload;

  @override
  int get hashCode => Object.hash(id, at, zone, title, body, payload);

  @override
  String toString() => 'PlannedReminder($id, $at, $title)';
}

/// 系統通知排程的最大數量（Android 對鬧鐘總數有上限，保守一點）
const int maxScheduledReminders = 50;

/// FNV-1a，取 31 位元（通知編號要是正的 32 位元整數）
int stableReminderId(String key) {
  var h = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    h ^= unit;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h & 0x7FFFFFFF;
}

/// 從待辦與住宿算出「現在起該有哪些提醒」：待辦是未完成、有提醒；住宿是有取消期限
/// （期限前 24 小時提醒，見 [Stay.cancelReminder]）。時間都要在 [now] 之後，
/// 依時間取最近的 [limit] 則。同一份行程裡完全相同的待辦與時間，用出現次序區分編號。
List<PlannedReminder> planReminders(
  Iterable<NoteTodo> todos,
  DateTime now, {
  Iterable<NoteStay> stays = const [],
  int limit = maxScheduledReminders,
  AppLocalizations? l10n,
}) {
  final text = l10n ?? zhL10n;
  final seen = <String, int>{};
  final all = <PlannedReminder>[];
  for (final t in todos) {
    final at = t.todo.reminder;
    if (at == null || t.todo.done) continue;
    final path = t.note.filePath;
    final zone = t.todo.reminderZone;
    final key = '$path|${t.todo.text}|${at.toIso8601String()}';
    final n = seen.update(key, (v) => v + 1, ifAbsent: () => 0);
    if (!reminderInstant(at, zone).isAfter(now)) continue;
    all.add(
      PlannedReminder(
        id: stableReminderId('$key|$n'),
        at: at,
        zone: zone,
        title: t.todo.text.isEmpty ? text.reminderTitle : t.todo.text,
        body: t.note.title,
        payload: path,
      ),
    );
  }
  for (final s in stays) {
    final at = s.stay.cancelReminder;
    if (at == null) continue;
    final path = s.note.filePath;
    final zone = s.stay.cancelZone;
    final key = '$path|stay|${s.stay.name}|${at.toIso8601String()}';
    final n = seen.update(key, (v) => v + 1, ifAbsent: () => 0);
    if (!reminderInstant(at, zone).isAfter(now)) continue;
    all.add(
      PlannedReminder(
        id: stableReminderId('$key|$n'),
        at: at,
        zone: zone,
        title: text.stayCancelDeadline(s.stay.name),
        body: s.note.title,
        payload: path,
      ),
    );
  }
  all.sort((a, b) {
    final c = reminderInstant(
      a.at,
      a.zone,
    ).compareTo(reminderInstant(b.at, b.zone));
    return c != 0 ? c : a.id.compareTo(b.id);
  });
  return all.length > limit ? all.sublist(0, limit) : all;
}

/// 系統端的排程器（Android 實作之後接上；測試用假的）
abstract class ReminderScheduler {
  /// 目前已排程的提醒
  Future<List<PlannedReminder>> pending();
  Future<void> schedule(PlannedReminder reminder);
  Future<void> cancel(int id);
}

/// 對帳的結果：要取消的編號、要（重新）排程的提醒
class ReminderDiff {
  final List<int> cancel;
  final List<PlannedReminder> schedule;
  const ReminderDiff({required this.cancel, required this.schedule});
  bool get isEmpty => cancel.isEmpty && schedule.isEmpty;
}

/// 比對「該有的」與「已排的」：不在該有裡的取消，沒排或內容不同的重排
ReminderDiff diffReminders(
  List<PlannedReminder> desired,
  List<PlannedReminder> scheduled,
) {
  final have = {for (final r in scheduled) r.id: r};
  final want = {for (final r in desired) r.id};
  return ReminderDiff(
    cancel: [
      for (final r in scheduled)
        if (!want.contains(r.id)) r.id,
    ],
    schedule: [
      for (final r in desired)
        if (have[r.id] != r) r,
    ],
  );
}

/// 讓 [scheduler] 的排程和 [desired] 一致，回傳做了什麼
Future<ReminderDiff> reconcileReminders(
  ReminderScheduler scheduler,
  List<PlannedReminder> desired,
) async {
  final diff = diffReminders(desired, await scheduler.pending());
  for (final id in diff.cancel) {
    await scheduler.cancel(id);
  }
  for (final r in diff.schedule) {
    await scheduler.schedule(r);
  }
  return diff;
}

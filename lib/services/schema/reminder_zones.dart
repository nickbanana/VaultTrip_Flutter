/// 提醒可以標明的時區。要支援新的時區，在這裡加一筆就好（解析、改寫、排程都會跟著用）。
class ReminderZone {
  /// IANA 時區代碼（交給 timezone 套件）
  final String id;

  /// 寫回檔案時用的標記，也是 UI 顯示的簡稱
  final String label;

  /// 讀檔時認得的寫法（要包含 [label]）
  final List<String> aliases;

  const ReminderZone(this.id, this.label, this.aliases);
}

const List<ReminderZone> reminderZones = [
  ReminderZone('Asia/Tokyo', 'JST', ['JST', '日本時間']),
];

/// 寫法 → 時區代碼（英文不分大小寫）
String? reminderZoneIdOf(String alias) {
  final a = alias.toUpperCase();
  for (final z in reminderZones) {
    if (z.aliases.any((x) => x.toUpperCase() == a)) return z.id;
  }
  return null;
}

/// 時區代碼 → 簡稱；不認得為 null
String? reminderZoneLabel(String? id) {
  if (id == null) return null;
  for (final z in reminderZones) {
    if (z.id == id) return z.label;
  }
  return null;
}

/// 比對 `⏰` 後面時區標記的 regex 片段（長的寫法優先）
String reminderZonePattern() {
  final all = [for (final z in reminderZones) ...z.aliases]
    ..sort((a, b) => b.length.compareTo(a.length));
  return all.map(RegExp.escape).join('|');
}

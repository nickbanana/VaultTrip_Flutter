import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _loaded = false;

/// 載入時區資料（只做一次）
void ensureTimezonesLoaded() {
  if (_loaded) return;
  tzdata.initializeTimeZones();
  _loaded = true;
}

/// 提醒寫的時間 [wall] 是哪個時間點。[zoneId] 是 null 就是手機當下的時區；
/// 認不得的時區代碼也當作手機時區。
DateTime reminderInstant(DateTime wall, String? zoneId) {
  if (zoneId == null) return wall;
  ensureTimezonesLoaded();
  try {
    return tz.TZDateTime(
      tz.getLocation(zoneId),
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
    );
  } on tz.LocationNotFoundException {
    return wall;
  }
}

/// 台灣的時區代碼：標明其他時區的提醒時，UI 會附上對應的台灣時間
const String homeZoneId = 'Asia/Taipei';

/// [wall] 是 [zoneId] 的時間，換算成台灣的時間（沒有時區的牆上時間）。
/// 認不得時區就回傳 null。
DateTime? toHomeWallTime(DateTime wall, String zoneId) {
  ensureTimezonesLoaded();
  try {
    final at = tz.TZDateTime(
      tz.getLocation(zoneId),
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
    );
    final home = tz.TZDateTime.from(at, tz.getLocation(homeZoneId));
    return DateTime(home.year, home.month, home.day, home.hour, home.minute);
  } on tz.LocationNotFoundException {
    return null;
  }
}

/// 內建鬧鐘只能設「時：分」，會響在下一個到來的那一刻，所以只接受 24 小時內的提醒。
/// 回傳該提醒換算成手機時區後的「時：分」（日期不用）；已過去或超過 24 小時回傳 null。
DateTime? phoneAlarmTime(DateTime wall, String? zoneId, DateTime now) {
  final instant = reminderInstant(wall, zoneId);
  if (!instant.isAfter(now)) return null;
  if (instant.isAfter(now.add(const Duration(hours: 24)))) return null;
  // 轉成手機時區的牆上時間（reminderInstant 對有時區的提醒回傳的是該時區的時間）
  return DateTime.fromMillisecondsSinceEpoch(instant.millisecondsSinceEpoch);
}

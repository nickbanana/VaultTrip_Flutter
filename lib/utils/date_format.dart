import 'package:vault_trip/l10n/app_localizations.dart';

/// `2027/03/12`
String formatDate(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/'
    '${d.day.toString().padLeft(2, '0')}';

/// 畫面上的短日期加星期：`3/14（日）`（英文 `3/14 (Sun)`）
String shortDateWithWeekday(AppLocalizations l10n, DateTime d) => l10n
    .dateWithWeekday('${d.month}/${d.day}', l10n.weekdayShort('${d.weekday}'));

/// `2027-03-12`（寫進筆記的格式）
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// 年月日的文字組成日期；不存在的日子（例如 2 月 30 日）回傳 null
DateTime? validDate(String y, String m, String d) {
  final year = int.parse(y), month = int.parse(m), day = int.parse(d);
  final date = DateTime(year, month, day);
  // DateTime 會把 2025-02-30 進位成別的日子
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

import 'package:flutter/foundation.dart';

/// 一天裡的時刻，以午夜起算的分鐘數表示（0–1440；1440 即 `24:00`，只用在範圍的結束）
@immutable
class ClockTime implements Comparable<ClockTime> {
  final int minutes;

  const ClockTime(this.minutes) : assert(minutes >= 0 && minutes <= 1440);

  /// [hour] 0–23（`24:00` 以 `ClockTime(1440)` 表示）、[minute] 0–59
  factory ClockTime.hm(int hour, int minute) {
    assert(hour >= 0 && hour <= 24 && minute >= 0 && minute <= 59);
    return ClockTime(hour * 60 + minute);
  }

  int get hour => minutes ~/ 60;
  int get minute => minutes % 60;

  /// `09:00`；[pad] 為 false 時小時不補零（`9:00`）；[colon] 可換成全形冒號
  String format({bool pad = true, String colon = ':'}) {
    final h = pad ? hour.toString().padLeft(2, '0') : '$hour';
    return '$h$colon${minute.toString().padLeft(2, '0')}';
  }

  bool operator <(ClockTime other) => minutes < other.minutes;
  bool operator >(ClockTime other) => minutes > other.minutes;

  @override
  int compareTo(ClockTime other) => minutes.compareTo(other.minutes);

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.minutes == minutes;

  @override
  int get hashCode => minutes.hashCode;

  @override
  String toString() => format();
}

/// 項目的時間：開始，以及可省略的結束
@immutable
class TimeRange {
  final ClockTime start;
  final ClockTime? end;

  const TimeRange(this.start, [this.end]);

  /// 結束早於開始（例如 `23:00-01:00`）；結束等於開始不算
  bool get crossesMidnight => end != null && end! < start;

  /// 時長；沒有結束時間為 null，跨午夜時加 24 小時
  Duration? get duration {
    final end = this.end;
    if (end == null) return null;
    final diff = end.minutes - start.minutes;
    return Duration(minutes: crossesMidnight ? diff + 24 * 60 : diff);
  }

  @override
  bool operator ==(Object other) =>
      other is TimeRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => end == null ? '$start' : '$start-$end';
}

/// 讀出來的行首時間，連同原文的寫法（改寫時沿用）
@immutable
class EntryTime {
  final TimeRange range;

  /// 時間那一段在文字裡的結尾位置（之後是分隔空白與內容）
  final int timeEnd;

  /// 內容開始的位置（時間與其後空白之後）
  final int bodyStart;

  /// 小時是否補零：兩位且以 0 開頭為 true、一位為 false、10 以上看不出來為 null
  final bool? pad;

  /// 冒號寫法（`:` 或 `：`）
  final String colon;

  /// 開始與結束之間的原文（含前後空白）；沒有結束時間為 null
  final String? separator;

  const EntryTime({
    required this.range,
    required this.timeEnd,
    required this.bodyStart,
    required this.pad,
    required this.colon,
    required this.separator,
  });
}

// 時 1–2 位數、冒號半形或全形、分 2 位數；範圍的分隔可含空白。
// 時間之後必須是空白或行尾（排除 `10:30:15`、`9:00am`）。
final RegExp _entryTime = RegExp(
  r'^(\d{1,2})([:：])(\d{2})(?:(\s*[-–—~～〜]\s*)(\d{1,2})([:：])(\d{2}))?(?=\s|$)',
);

/// 讀出項目文字（bullet 之後的整段）行首的時間；沒有時間回傳 null
EntryTime? parseEntryTime(String text) {
  final match = _entryTime.firstMatch(text);
  if (match == null) return null;

  final startHour = int.parse(match.group(1)!);
  final startMinute = int.parse(match.group(3)!);
  if (startHour > 23 || startMinute > 59) return null;
  final start = ClockTime.hm(startHour, startMinute);

  ClockTime? end;
  if (match.group(4) != null) {
    final endHour = int.parse(match.group(5)!);
    final endMinute = int.parse(match.group(7)!);
    // 結束可以是 24:00（當天結束），其他時間照一般規則
    final valid =
        endMinute <= 59 && (endHour <= 23 || (endHour == 24 && endMinute == 0));
    if (!valid) return null;
    end = ClockTime.hm(endHour, endMinute);
  }

  bool? padOf(String digits) {
    if (digits.length == 1) return false;
    return digits.startsWith('0') ? true : null;
  }

  var bodyStart = match.end;
  while (bodyStart < text.length && text[bodyStart].trim().isEmpty) {
    bodyStart++;
  }
  return EntryTime(
    range: TimeRange(start, end),
    timeEnd: match.end,
    bodyStart: bodyStart,
    pad: padOf(match.group(1)!) ?? padOf(match.group(5) ?? ''),
    colon: match.group(2)!,
    separator: match.group(4),
  );
}

/// 時間範圍寫成文字，例如 `09:00-10:30`
String formatTimeRange(
  TimeRange range, {
  bool pad = true,
  String colon = ':',
  String separator = '-',
}) {
  final start = range.start.format(pad: pad, colon: colon);
  final end = range.end;
  return end == null
      ? start
      : '$start$separator${end.format(pad: pad, colon: colon)}';
}

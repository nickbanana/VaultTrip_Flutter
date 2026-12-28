import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show CalendarDay;
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';
import 'package:vault_trip/utils/date_format.dart';

/// 桌面小工具用的行程項目：某一天單日內容裡有行首時間的最上層項目
class WidgetEntry {
  final DateTime start;
  final DateTime end;

  /// 拿掉 Markdown 記號之後的項目文字
  final String title;

  /// `09:00–10:30`；沒有結束時間時只有 `09:00`
  final String timeLabel;

  /// 點小工具要開的單日頁：所在行程筆記、區塊與序號
  final String path;
  final String section;
  final int index;

  const WidgetEntry({
    required this.start,
    required this.end,
    required this.title,
    required this.timeLabel,
    required this.path,
    required this.section,
    required this.index,
  });
}

/// 小工具在某一段時間顯示的內容。[from] 起生效，直到下一個畫面的 [from]。
class WidgetFrame {
  final DateTime from;

  /// 第一行小字：`今天 12/15（二）· 下一個`
  final String header;

  /// 主要文字：項目名稱，或「今天沒有更多行程」
  final String title;

  /// 時間；沒有項目時為 null
  final String? timeLabel;

  /// 點下去開的單日頁；沒有項目時為 null（只開 app）
  final WidgetEntry? entry;

  const WidgetFrame({
    required this.from,
    required this.header,
    required this.title,
    this.timeLabel,
    this.entry,
  });

  @override
  bool operator ==(Object other) =>
      other is WidgetFrame &&
      other.header == header &&
      other.title == title &&
      other.timeLabel == timeLabel &&
      other.entry == entry;

  @override
  int get hashCode => Object.hash(header, title, timeLabel, entry);
}

/// 一次最多排幾個畫面（每個畫面是一張圖）
const int maxWidgetFrames = 40;

/// 往後算幾天（含今天）
const int widgetHorizonDays = 5;

final RegExp _mdLink = RegExp(r'\[([^\[\]]*)\]\((?:[^()]|\([^()]*\))*\)');

/// 項目文字拿掉 Markdown 記號：`[[檔案#景點|別名]]` 留別名（沒有別名就留 `#` 後面的景點名，
/// 連到整份筆記的留檔名），
/// `[文字](網址)` 留文字，粗體、斜體、刪除線、行內程式碼的記號去掉
String plainItemTitle(String markdown) {
  var text = markdown.replaceAllMapped(wikilinkPattern, (m) {
    final inner = m.group(1)!;
    final bar = inner.indexOf('|');
    if (bar >= 0) return inner.substring(bar + 1);
    final hash = inner.indexOf('#');
    return hash >= 0 && hash < inner.length - 1
        ? inner.substring(hash + 1)
        : inner.split('/').last;
  });
  text = text.replaceAllMapped(_mdLink, (m) => m.group(1)!);
  text = text.replaceAll(RegExp(r'[*`]+|__|~~'), '');
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _timeLabel(TimeRange t) {
  final end = t.end;
  return end == null || end == t.start
      ? t.start.format()
      : '${t.start.format()}–${end.format()}';
}

/// 這一天有時間的項目。有方案時：採用的方案（含採用的子方案）加共用項目；
/// 都沒採用就只算共用項目（方案底下的項目是「還沒決定」，不當成下一個行程）。
List<WidgetEntry> widgetEntriesOf(CalendarDay day) {
  final section = day.section;
  final index = day.index;
  if (section == null || index == null) return const [];
  var body = DayBody.parse(day.view.content ?? '');
  final plans = body.plansOf();
  if (plans != null) {
    final adopted = plans.plans.where((p) => p.adopted).firstOrNull;
    if (adopted != null) {
      final sub = adopted.subPlans.where((p) => p.adopted).firstOrNull;
      body = body.planView(adopted, sub: sub).body;
    }
  }
  final date = day.date;
  DateTime at(int minutes) =>
      DateTime(date.year, date.month, date.day, 0, minutes);
  return [
    for (final e in timelineEventsOf(body))
      WidgetEntry(
        start: at(e.startMinutes),
        end: at(e.endMinutes),
        title: plainItemTitle(body.blocks[e.index].body),
        timeLabel: _timeLabel(e.time),
        path: day.note.filePath,
        section: section,
        index: index,
      ),
  ];
}

/// 所有行程的項目，依開始時間排序
List<WidgetEntry> collectWidgetEntries(Iterable<CalendarDay> days) {
  final all = [for (final d in days) ...widgetEntriesOf(d)];
  all.sort((a, b) {
    final byStart = a.start.compareTo(b.start);
    return byStart != 0 ? byStart : a.end.compareTo(b.end);
  });
  return all;
}

String _dayLabel(AppLocalizations l10n, DateTime d) =>
    l10n.widgetTodayLabel(shortDateWithWeekday(l10n, d));

WidgetFrame _expiredFrame(AppLocalizations l10n, DateTime from) => WidgetFrame(
  from: from,
  header: l10n.widgetExpiredHeader,
  title: l10n.widgetExpiredTitle,
);

/// 算出從 [now] 起小工具該依序顯示的畫面。
///
/// 每一天從 0 點起，顯示「結束時間還沒到的第一個項目」：開始前是「下一個」，
/// 開始後（到結束）是「進行中」；都結束了顯示「今天沒有更多行程」；這天完全沒有項目顯示
/// 「今天沒有安排行程」。往後算 [days] 天，最後一個畫面提醒開啟 app 更新。
/// 第一個畫面的 [WidgetFrame.from] 一定不晚於 [now]。
List<WidgetFrame> planWidgetFrames(
  List<WidgetEntry> entries,
  DateTime now, {
  int days = widgetHorizonDays,
  AppLocalizations? l10n,
}) {
  final text = l10n ?? zhL10n;
  final today = DateTime(now.year, now.month, now.day);
  final frames = <WidgetFrame>[];
  for (var d = 0; d < days; d++) {
    final date = DateTime(today.year, today.month, today.day + d);
    final next = DateTime(date.year, date.month, date.day + 1);
    final day = [
      for (final e in entries)
        if (!e.start.isBefore(date) && e.start.isBefore(next)) e,
    ];
    final points = <DateTime>{
      date,
      for (final e in day) ...[e.start, if (e.end.isBefore(next)) e.end],
    }.toList()..sort();
    for (final at in points) {
      final entry = day.where((e) => e.end.isAfter(at)).firstOrNull;
      final label = _dayLabel(text, date);
      frames.add(
        entry == null
            ? WidgetFrame(
                from: at,
                header: label,
                title: day.isEmpty
                    ? text.widgetNothingPlanned
                    : text.widgetNothingMore,
              )
            : WidgetFrame(
                from: at,
                header:
                    '$label · ${entry.start.isAfter(at) ? text.widgetNext : text.widgetOngoing}',
                title: entry.title,
                timeLabel: entry.timeLabel,
                entry: entry,
              ),
      );
    }
  }
  final horizon = DateTime(today.year, today.month, today.day + days);
  frames.add(_expiredFrame(text, horizon));

  // 連續相同的畫面合併；已經過去的畫面只留最後一個（現在在用的）
  final merged = <WidgetFrame>[];
  for (final f in frames) {
    if (merged.isNotEmpty && merged.last == f) continue;
    merged.add(f);
  }
  var current = 0;
  for (var i = 0; i < merged.length; i++) {
    if (!merged[i].from.isAfter(now)) current = i;
  }
  final result = merged.sublist(current);
  if (result.length <= maxWidgetFrames) return result;
  // 排不下時最後一個仍要是「已過期」，否則會一直停在舊的項目
  return [
    ...result.take(maxWidgetFrames - 1),
    _expiredFrame(text, result[maxWidgetFrames - 1].from),
  ];
}

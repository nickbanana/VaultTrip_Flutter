import 'day_places.dart';

/// 景點「公休」欄位的寫法（用 [DateTime.weekday] 的 1＝週一…7＝週日）。
///
/// 認 `週一`、`周一`、`星期一`、`禮拜一`（前面可加 `每`），也認連寫的 `週一四`、`週六日`，
/// 和用頓號、逗號、斜線分開的 `週一、週四`、`週一、四`；`週末`＝六與日。
/// 認不得的字（例如 `不定休`、`過年`）略過，所以認不出來時是空集合，不會誤報。
Set<int> parseClosedWeekdays(String? text) {
  if (text == null || text.trim().isEmpty) return const {};
  const digits = {
    '一': 1,
    '二': 2,
    '三': 3,
    '四': 4,
    '五': 5,
    '六': 6,
    '日': 7,
    '天': 7,
  };
  final days = <int>{};
  if (RegExp('[週周]末').hasMatch(text)) days.addAll(const [6, 7]);
  // 「週」「星期」「禮拜」後面接的連續星期字，之後用頓號等接上的單字也算（週一、四）
  final prefix = RegExp(
    r'(?:星期|禮拜|礼拜|[週周])([一二三四五六日天](?:[\s,，、/／和及]*[一二三四五六日天])*)',
  );
  for (final m in prefix.allMatches(text)) {
    for (final ch in m.group(1)!.split('')) {
      final d = digits[ch];
      if (d != null) days.add(d);
    }
  }
  return days;
}

/// [places] 裡 [date] 那天公休的景點
List<ListedPlace> closedPlacesOn(DateTime date, List<ListedPlace> places) => [
  for (final p in places)
    if (parseClosedWeekdays(p.view.closedDays).contains(date.weekday)) p,
];

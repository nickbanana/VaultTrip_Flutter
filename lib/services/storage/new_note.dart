import 'package:path/path.dart' as p;

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../itinerary/day_list.dart';
import '../itinerary/wishlist_return.dart' show safeFileStem;
import '../schema/day_structure.dart';
import '../schema/schema_parser.dart';
import 'place_list_creator.dart';
import 'vault_storage.dart';
import 'package:vault_trip/l10n/active_l10n.dart';

/// [path] 所在的資料夾；在最上層是空字串
String folderOf(String path) {
  final dir = p.posix.dirname(path);
  return dir == '.' ? '' : dir;
}

/// 資料夾加檔名；[folder] 空字串是最上層
String pathIn(String folder, String name) =>
    folder.isEmpty ? name : '$folder/$name';

/// 日期最接近 [date] 的行程筆記；都沒有日期就是第一份，沒有行程筆記為 null
ItineraryNote? nearestItinerary(
  Iterable<ItineraryNote> notes,
  VaultSchema schema,
  DateTime date,
) {
  final list = buildDayList(notes, schema);
  final days = [for (final g in list.groups) ...g.days];
  if (days.isEmpty) return list.undated.firstOrNull;
  return days.reduce((a, b) {
    final x = a.date.difference(date).abs();
    return b.date.difference(date).abs() < x ? b : a;
  }).note;
}

/// 新的行程筆記放哪個資料夾：schema 寫的，否則和日期最近的那份同一個
String folderForItinerary(VaultSchema schema, ItineraryNote? nearest) =>
    schema.folders.itinerary ??
    (nearest == null ? '' : folderOf(nearest.filePath));

/// 新的景點清單放哪個資料夾：schema 寫的，否則見 [directoryForNewPlaceList]
String folderForPlaceList(
  VaultSchema schema,
  Iterable<String> existingListPaths, {
  required bool defaultDirectoryExists,
}) =>
    schema.folders.places ??
    directoryForNewPlaceList(
      existingListPaths,
      defaultDirectoryExists: defaultDirectoryExists,
    );

/// 新的一天要不要自己一個檔案：看現有的習慣，超過一半的行程筆記只有一天就是。
/// 還沒有行程筆記也是（一天一份是預設）
bool newDayGetsOwnFile(Iterable<ItineraryNote> notes) {
  final counts = [for (final n in notes) dayCountOf(n)];
  return counts.where((c) => c == 1).length * 2 > counts.length ||
      counts.isEmpty;
}

/// [date] 自己一個檔案時的檔名（不含 `.md`）：`行程-0221`
String itineraryStem(DateTime date) =>
    '行程-${date.month.toString().padLeft(2, '0')}'
    '${date.day.toString().padLeft(2, '0')}';

/// 新行程筆記的骨架：schema 的所有區塊，內容空白，之後在 app 裡就能編輯。
/// 代購寫在獨立的代購清單，不放
String newItineraryContent(VaultSchema schema) => [
  for (final s in schema.itinerary.sections)
    if (s.heading != schema.itinerary.shoppingHeading) '## ${s.heading}\n',
].join('\n');

/// 新行程筆記的內容：[newItineraryContent] 加上 [days] 每天的標題，內容空白
String itineraryContentFor(VaultSchema schema, Iterable<DateTime> days) =>
    days.fold(
      newItineraryContent(schema),
      (content, date) =>
          insertDay(content: content, schema: schema, date: date),
    );

/// 建立只有 [date] 這一天的行程筆記，回傳路徑。同名就在檔名後面加數字，不覆蓋。
Future<String> createItineraryForDay({
  required VaultStorage storage,
  required VaultSchema schema,
  required String folder,
  required DateTime date,
}) async {
  final content = itineraryContentFor(schema, [date]);
  final stem = safeFileStem(itineraryStem(date));
  for (var n = 1; n < 100; n++) {
    final path = pathIn(folder, n == 1 ? '$stem.md' : '$stem$n.md');
    if (await storage.createIfMissing(path, content)) return path;
  }
  throw StateError('無法建立行程筆記');
}

/// 新待選行程的內容，格式和現有的待選檔案相同。[points] 是景點連結（`[[…]]`）或
/// 自己打的文字；文字寫成粗體，待選頁才認得這個點。沒填的部分不寫。
String newWishContent({
  String region = '',
  String description = '',
  List<String> points = const [],
}) {
  String line(String text) => text.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  final blocks = [
    if (region.trim().isNotEmpty) '區域：${line(region)}',
    if (description.trim().isNotEmpty) ...[
      '## 說明',
      description.replaceAll('\r\n', '\n').trim(),
    ],
    '## 路線',
    if (points.isNotEmpty)
      [
        for (final p in points)
          p.startsWith('[[')
              ? '- ${line(p)}'
              : '- **${line(p).replaceAll('**', '')}**',
      ].join('\n'),
  ];
  return '${blocks.join('\n\n')}\n';
}

/// 在 [folder] 建立待選行程，回傳路徑。同名就在檔名後面加數字，不覆蓋。
/// 內容會被認成行程或景點清單時（說明裡有那種標題）丟 [FormatException]。
Future<String> createWish({
  required VaultStorage storage,
  required VaultSchema schema,
  required String folder,
  required String name,
  required String content,
}) async {
  final parsed = SchemaParser(schema).parse(filePath: 'x.md', content: content);
  if (parsed is! GenericNote) {
    throw FormatException(activeL10n.errNotesHaveHeadings);
  }
  final stem = safeFileStem(name.trim());
  for (var n = 1; n < 100; n++) {
    final path = pathIn(folder, n == 1 ? '$stem.md' : '$stem$n.md');
    if (await storage.createIfMissing(path, content)) return path;
  }
  throw StateError('無法建立待選行程');
}

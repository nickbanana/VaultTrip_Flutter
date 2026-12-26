import 'package:path/path.dart' as p;

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../itinerary/day_list.dart';
import '../itinerary/wishlist_return.dart' show safeFileStem;
import '../schema/day_structure.dart';
import 'place_list_creator.dart';
import 'vault_storage.dart';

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

/// 建立只有 [date] 這一天的行程筆記，回傳路徑。同名就在檔名後面加數字，不覆蓋。
Future<String> createItineraryForDay({
  required VaultStorage storage,
  required VaultSchema schema,
  required String folder,
  required DateTime date,
}) async {
  final content = insertDay(
    content: newItineraryContent(schema),
    schema: schema,
    date: date,
  );
  final stem = safeFileStem(itineraryStem(date));
  for (var n = 1; n < 100; n++) {
    final path = pathIn(folder, n == 1 ? '$stem.md' : '$stem$n.md');
    if (await storage.createIfMissing(path, content)) return path;
  }
  throw StateError('無法建立行程筆記');
}

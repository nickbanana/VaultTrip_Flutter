import '../../models/vault_schema.dart';
import '../schema/place_inserter.dart';
import 'vault_storage.dart';
import 'package:vault_trip/l10n/active_l10n.dart';

/// 空資料夾範例使用的景點資料夾；沒有任何清單可參考時，只有它存在才採用
const placeListDirectory = '04_景點筆記';

/// 新清單該放的資料夾（空字串是根目錄）：
/// 已有清單就放在最多清單所在的資料夾，否則 [placeListDirectory] 存在才用它，
/// 都沒有就放根目錄（資料夾結構是平的）。
String directoryForNewPlaceList(
  Iterable<String> existingListPaths, {
  required bool defaultDirectoryExists,
}) {
  final counts = <String, int>{};
  for (final path in existingListPaths) {
    final slash = path.lastIndexOf('/');
    final dir = slash < 0 ? '' : path.substring(0, slash);
    counts[dir] = (counts[dir] ?? 0) + 1;
  }
  if (counts.isNotEmpty) {
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }
  return defaultDirectoryExists ? placeListDirectory : '';
}

/// 旅途資料夾裡所有非隱藏的資料夾（含空資料夾），加上根目錄與 [extra]。
/// 空字串是根目錄；結果已排序，根目錄在最前面。
Future<List<String>> candidateDirectories(
  VaultStorage storage, {
  Iterable<String> extra = const [],
}) async {
  final dirs = <String>{'', ...extra};
  Future<void> walk(String directory) async {
    for (final entry in await storage.list(directory)) {
      if (!entry.isDirectory || entry.isHidden) continue;
      dirs.add(entry.path);
      await walk(entry.path);
    }
  }

  await walk('');
  return dirs.toList()..sort();
}

final _badFileNameChars = RegExp(r'[\\/:*?"<>|\u0000-\u001f]');

/// 新清單的內容：標題加上 schema 裡所有放景點的區塊（都是空的）
String newPlaceListContent(String title, VaultSchema schema) {
  final headings = [
    for (final section in schema.placeList.sections)
      if (section.hasItems) '## ${section.heading}',
  ];
  return '# $title\n\n${headings.join('\n\n\n')}\n';
}

/// 在旅途資料夾裡建立一份空的景點清單，回傳檔案路徑。
/// 同名檔案已存在時不覆蓋，丟出 [PlaceInsertException]。
Future<String> createPlaceList({
  required VaultStorage storage,
  required VaultSchema schema,
  required String name,
  String directory = '',
}) async {
  final title = name.trim();
  if (title.isEmpty) throw PlaceInsertException(activeL10n.errListNameRequired);
  if (title.startsWith('.') || _badFileNameChars.hasMatch(title)) {
    throw PlaceInsertException(activeL10n.errListNameChars);
  }
  final path = directory.isEmpty ? '$title.md' : '$directory/$title.md';
  final created = await storage.createIfMissing(
    path,
    newPlaceListContent(title, schema),
  );
  if (!created) throw PlaceInsertException(activeL10n.errNoteExists(title));
  return path;
}

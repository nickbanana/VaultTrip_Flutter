import '../../models/item_views.dart';
import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../wikilink/wikilink_resolver.dart';

/// 行程裡可以引用的一個景點（景點清單筆記中的一個項目）
class PlaceCandidate {
  /// 景點清單筆記的路徑（相對於旅途資料夾）
  final String filePath;

  /// 景點清單筆記的標題（檔名，不含副檔名）
  final String noteTitle;

  /// 景點所在區塊的標題（H2）
  final String section;

  /// 景點名稱（項目標題）
  final String name;

  /// 要插入行程的 wikilink：`[[檔名#景點名稱|景點名稱]]`
  final String wikilink;

  const PlaceCandidate({
    required this.filePath,
    required this.noteTitle,
    required this.section,
    required this.name,
    required this.wikilink,
  });
}

/// Obsidian 產生標題連結時會把這些字元換成空格（它們在連結語法裡有特殊意義）
final RegExp _headingSpecialChars = RegExp(r'[#|^:\[\]\\]');

/// 組出指向 [filePath] 裡標題 [name] 的 wikilink。
/// 檔案路徑用最短、且能唯一指到該檔案的寫法（先試檔名，同名時再加上層資料夾）。
String buildPlaceWikilink({
  required String filePath,
  required String name,
  required VaultLinkIndex index,
}) {
  final withoutExt = filePath.toLowerCase().endsWith('.md')
      ? filePath.substring(0, filePath.length - 3)
      : filePath;
  final parts = withoutExt.split('/');
  var linkpath = withoutExt;
  for (var i = parts.length - 1; i >= 0; i--) {
    final candidate = parts.sublist(i).join('/');
    if (index.resolve(candidate) == filePath) {
      linkpath = candidate;
      break;
    }
  }
  final heading = name
      .replaceAll(_headingSpecialChars, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final alias = name
      .replaceAll('|', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return '[[$linkpath#$heading|$alias]]';
}

/// 從所有已解析的筆記收集可引用的景點（依筆記檔名、區塊與檔案內的順序）。
/// 沒有名稱的項目略過（連結沒有目標）。
List<PlaceCandidate> collectPlaceCandidates({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
}) {
  final locationNotes = notes.whereType<LocationNote>().toList()
    ..sort((a, b) => a.filePath.compareTo(b.filePath));
  final candidates = <PlaceCandidate>[];
  for (final note in locationNotes) {
    final title = _titleOf(note.filePath);
    for (final section in schema.placeList.sections) {
      if (!section.hasItems) continue;
      final items = note.data[section.heading];
      if (items is! List) continue;
      for (final item in items.whereType<Map<String, dynamic>>()) {
        final name = PlaceItemView(schema.placeItem, item).name?.trim();
        if (name == null || name.isEmpty) continue;
        candidates.add(
          PlaceCandidate(
            filePath: note.filePath,
            noteTitle: title,
            section: section.heading,
            name: name,
            wikilink: buildPlaceWikilink(
              filePath: note.filePath,
              name: name,
              index: index,
            ),
          ),
        );
      }
    }
  }
  return candidates;
}

String _titleOf(String path) {
  final base = path.split('/').last;
  return base.toLowerCase().endsWith('.md')
      ? base.substring(0, base.length - 3)
      : base;
}

/// 依關鍵字（不分大小寫）篩選景點名稱、所在區塊與筆記標題；空白關鍵字回傳全部
List<PlaceCandidate> filterPlaceCandidates(
  List<PlaceCandidate> candidates,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return candidates;
  return [
    for (final c in candidates)
      if ('${c.name} ${c.section} ${c.noteTitle}'.toLowerCase().contains(q)) c,
  ];
}

/// 找出 [linktext]（`[[` 與 `]]` 之間的文字）指的景點；不是指向景點清單裡某個景點的連結回傳 null
PlaceCandidate? findPlaceCandidate(
  String linktext,
  List<PlaceCandidate> candidates,
  VaultLinkIndex index,
) {
  final target = parseLinktext(linktext);
  if (!target.subpath.startsWith('#')) return null;
  final file = index.resolve(target.path);
  if (file == null) return null;
  final heading = target.subpath.substring(1);
  return candidates
      .where((c) => c.filePath == file && headingMatches(c.name, heading))
      .firstOrNull;
}

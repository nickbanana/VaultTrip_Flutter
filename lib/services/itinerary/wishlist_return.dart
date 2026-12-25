import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

/// 標記項目時間還沒定案的說明字樣（不放進 schema）
const String tentativeMark = '時間暫定';

/// 沒有設定、也沒自動找到待選資料夾時，退回待選預設建立的資料夾名稱
const String defaultWishlistFolder = '待選行程';

const String _fallbackStem = '退回的行程';
const int _maxStemLength = 60;

final RegExp _tentativeTrim = RegExp(r'[（()）。.\s]+');
final RegExp _badFilenameChars = RegExp(r'[\x00-\x1F\x7F\\/:*?"<>|#^[\]]');
final RegExp _bulletLine = RegExp(r'^[ \t]*[-*+][ \t]+');

bool _isOnlyTentative(String text) =>
    text.replaceAll(_tentativeTrim, '') == tentativeMark;

/// 找出可以退回的既有待選檔案。
///
/// 只看項目那一行的連結：先比對待選檔案（`linked` 為 true，只會有一個，不提供建立新檔案），
/// 再比對景點（任何待選檔案連到同一個景點就列入，`linked` 為 false）。
({List<WishlistTrip> trips, bool linked}) findReturnTrips({
  required DayBody body,
  required int index,
  required List<WishlistTrip> trips,
  required List<PlaceCandidate> places,
  required VaultLinkIndex linkIndex,
  required String sourcePath,
}) {
  final line = body.blocks[index].body;
  final matches = wikilinkPattern.allMatches(line).toList();
  if (matches.isEmpty) return (trips: const [], linked: false);

  final byPath = {for (final t in trips) t.note.filePath: t};
  for (final m in matches) {
    final target = parseLinktext(m.group(1)!);
    final file = linkIndex.resolve(target.path, sourcePath: sourcePath);
    if (file != null && byPath.containsKey(file)) {
      return (trips: [byPath[file]!], linked: true);
    }
  }

  final placeLinks = <String>{};
  for (final m in matches) {
    final candidate = findPlaceCandidate(m.group(1)!, places, linkIndex);
    if (candidate != null) placeLinks.add(candidate.wikilink);
  }
  if (placeLinks.isEmpty) return (trips: const [], linked: false);

  final matched = [
    for (final trip in trips)
      if (trip.points.any(
        (p) => p.wikilink != null && placeLinks.contains(p.wikilink),
      ))
        trip,
  ];
  return (trips: matched, linked: false);
}

/// 說明裡值得帶走的行（[unitLines] 是外層縮排已拿掉的單位行）：
/// 去掉只寫「時間暫定」的行，以及 [existing] 已經有的點（底下沒有子項目才去掉）。
/// 有 [existing] 時項目那一行不會寫進檔案，所以它除了連結還有別的文字（`晚餐 [[…]] 訂位 1234`）
/// 就連同時間當成第一行一起帶，不會無聲消失。
List<String> returnDetails(List<String> unitLines, {WishlistTrip? existing}) {
  final body = DayBody.parse(unitLines.join('\n'));
  if (body.blocks.isEmpty) return const [];
  final existingPoints = <String>{
    if (existing != null)
      for (final p in existing.points) ...[p.text.trim(), p.name.trim()],
  };
  final head = body.blocks.first;
  final headHasText = head.body
      .replaceAll(wikilinkPattern, '')
      .trim()
      .isNotEmpty;
  final childIndent = body.blocks
      .skip(1)
      .where((b) => b.isItem)
      .map((b) => b.indent)
      .firstOrNull;
  final kept = <String>[
    if (existing != null && headHasText)
      '${childIndent ?? '  '}${head.marker}${head.text}',
  ];
  var i = 1;
  while (i < body.blocks.length) {
    final block = body.blocks[i];
    final isLeaf = body.attachedEnd(i) == i + 1;
    if (block.isItem && isLeaf) {
      final text = block.text.trim();
      if (_isOnlyTentative(text) || existingPoints.contains(text)) {
        i++;
        continue;
      }
    }
    kept.addAll(block.lines);
    i++;
  }
  return kept;
}

/// 從項目內容（行首時間之後）產生可用的待選檔名（不含 `.md`）。
String returnFileStem(String itemBody) {
  final split = splitTitleAndPlace(itemBody);
  var raw = plainEventTitle(split.title);
  if (raw.isEmpty && split.place != null) {
    raw = plainEventTitle('[[${split.place!}]]');
  }
  return safeFileStem(raw);
}

/// 把任意文字變成可以當檔名的字（不含 `.md`）：拿掉路徑分隔與特殊符號、
/// 開頭的點，太長就截短；什麼都不剩時用預設名稱
String safeFileStem(String text) {
  var clean = text
      .replaceAll(_badFilenameChars, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  if (clean.runes.length > _maxStemLength) {
    clean = String.fromCharCodes(
      clean.runes.take(_maxStemLength),
    ).replaceAll(RegExp(r'[.\s]+$'), '');
  }
  return clean.isEmpty ? _fallbackStem : clean;
}

/// 在 [folder] 下找不和 [existingFiles] 重複的待選檔案路徑（`<stem>.md`、`<stem>2.md`…）。
String availableWishlistPath({
  required String folder,
  required String stem,
  required Iterable<String> existingFiles,
}) {
  final existing = existingFiles.map((e) => e.toLowerCase()).toSet();
  final prefix = folder.isEmpty
      ? ''
      : (folder.endsWith('/') ? folder : '$folder/');
  for (var n = 1; n < 100; n++) {
    final candidate = n == 1 ? '$prefix$stem.md' : '$prefix$stem$n.md';
    if (!existing.contains(candidate.toLowerCase())) return candidate;
  }
  return '$prefix$stem.md';
}

/// 建立新的待選行程檔案內容（沿用待選行程格式）。
String newWishlistContent({
  required List<String> unitLines,
  required TimeRange? time,
  required DateTime? date,
  required bool hasPlace,
}) {
  final body = DayBody.parse(unitLines.join('\n'));
  final headText = body.blocks.isEmpty ? '' : body.blocks.first.body.trim();
  final alreadyBold =
      headText.startsWith('**') &&
      headText.endsWith('**') &&
      headText.length > 4;
  final routeHead = hasPlace || alreadyBold ? '- $headText' : '- **$headText**';
  final details = returnDetails(unitLines);

  final buf = StringBuffer();
  if (date != null) {
    final when = time == null
        ? formatDate(date)
        : '${formatDate(date)} ${formatTimeRange(time)}';
    buf.writeln('## 說明');
    buf.writeln();
    buf.writeln('原本排在 $when。');
    buf.writeln();
  }
  buf.writeln('## 路線');
  buf.writeln();
  buf.writeln(routeHead);
  for (final line in details) {
    buf.writeln(line);
  }
  return buf.toString();
}

/// 把退回時的說明補到既有待選檔案最後；[content] 原文逐字保留在開頭。
String appendReturnDetails(
  String content, {
  required DateTime? date,
  required List<String> details,
}) {
  if (details.isEmpty) return content;
  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final header = date == null ? '- 退回時的說明' : '- ${formatDate(date)} 退回時的說明';
  final block = [header, ...details].join(nl);
  final trimmed = content.trimRight();
  if (trimmed.isEmpty) return '$content$block$nl';
  final lastLine = trimmed.split('\n').last.replaceAll('\r', '');
  final isBullet = _bulletLine.hasMatch(lastLine);
  final endsWithBlank = content.endsWith('$nl$nl') || content.endsWith('\n\n');
  final endsWithNl = content.endsWith('\n');
  final sep = endsWithBlank
      ? ''
      : isBullet
      ? (endsWithNl ? '' : nl)
      : (endsWithNl ? nl : '$nl$nl');
  return '$content$sep$block$nl';
}

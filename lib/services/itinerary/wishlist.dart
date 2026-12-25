import 'package:flutter/foundation.dart';

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../../widgets/itinerary/itinerary_calendar.dart'
    show collectCalendarDays;
import '../schema/day_body.dart';
import '../wikilink/wikilink_resolver.dart';
import 'day_places.dart';
import 'place_reference.dart';

/// 沒有景點連結、也沒寫「區域：」的待選行程歸在這個區域
const String wishlistNoRegion = '未分區';

/// 沒有設定時，自動認得的待選行程資料夾名稱（依序找第一個存在的）
const List<String> wishlistFolderNames = ['待選行程', '待選', '候選行程'];

final RegExp _wikilink = RegExp(r'\[\[([^\[\]]+)\]\]');

/// 設定的資料夾 [configured]，沒設定就找名稱符合 [wishlistFolderNames] 的資料夾
/// （[directories] 是旅途裡所有資料夾的路徑）。都沒有為 null。
String? effectiveWishlistFolder(
  String? configured,
  Iterable<String> directories,
) {
  if (configured != null && configured.isNotEmpty) return configured;
  final dirs = directories.toSet();
  for (final name in wishlistFolderNames) {
    if (dirs.contains(name)) return name;
  }
  return null;
}

/// 待選行程裡的一個點：有景點連結的用連結，沒有就只有名稱（純文字，不建景點）
@immutable
class WishlistPoint {
  final String name;

  /// 景點連結（`[[檔名#景點|景點]]`）；沒有連結為 null，排進某天時寫純文字
  final String? wikilink;

  /// 排進某天時預設要不要勾（交通、適合這類不是點的預設不勾）
  final bool defaultChecked;

  const WishlistPoint(this.name, {this.wikilink, this.defaultChecked = true});

  /// 排進某天時寫的那一行內容
  String get text => wikilink ?? name;
}

/// 一個待選行程：待選資料夾裡的一個檔案（檔案裡的 `##` 只當內文，不拆）
@immutable
class WishlistTrip {
  final GenericNote note;

  /// 檔案裡的點：景點連結與粗體的第一層項目，依出現順序
  final List<WishlistPoint> points;

  /// 區域：有景點連結時是景點最多的景點清單筆記標題；沒有就用檔案裡
  /// 「區域：」那行，也沒寫是 [wishlistNoRegion]
  final String region;

  /// 已經排進哪幾天（有日期的才列，由早到晚）
  final List<DateTime> scheduledDates;

  const WishlistTrip({
    required this.note,
    required this.points,
    required this.region,
    required this.scheduledDates,
  });

  String get title => _noteTitleOf(note.filePath);
  bool get scheduled => scheduledDates.isNotEmpty;
}

/// 預設不勾的點名稱（不是點的粗體項目）
const Set<String> _notPointNames = {'交通', '適合', '來源', '備註', '說明'};

/// 最上層的 `區域：小田原`（可以是清單項目）；還沒建景點的待選行程用它分區
final RegExp _regionLine = RegExp(
  r'^(?:[-*+][ \t]+)?區域[：:][ \t]*(\S.*?)\s*$',
  multiLine: true,
);

final RegExp _boldItem = RegExp(r'^[-*+][ \t]+\*\*(.+?)\*\*');

String _noteTitleOf(String path) {
  final base = path.split('/').last;
  return base.toLowerCase().endsWith('.md')
      ? base.substring(0, base.length - 3)
      : base;
}

/// 待選資料夾 [folder] 底下的待選行程：每個一般筆記一個。
/// 點從景點連結與粗體第一層項目找；已排的日期從各行程筆記的單日內容裡
/// 連到這個檔案的連結找。依區域（未分區最後）、再依檔名排序。
List<WishlistTrip> collectWishlist({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
  required String folder,
}) {
  final prefix = folder.endsWith('/') ? folder : '$folder/';
  final placesByFile = <String, List<ListedPlace>>{
    for (final note in notes.whereType<LocationNote>())
      note.filePath: listedPlacesOf(note, schema),
  };
  final wishNotes = [
    for (final n in notes.whereType<GenericNote>())
      if (n.filePath.startsWith(prefix)) n,
  ];
  final wishPaths = {for (final n in wishNotes) n.filePath};

  // 單日內容連到待選檔案的日期
  final scheduled = <String, Set<DateTime>>{};
  for (final day in collectCalendarDays(
    notes.whereType<ItineraryNote>(),
    schema,
  )) {
    final content = day.view.content;
    if (content == null || content.isEmpty) continue;
    final date = DateTime(day.date.year, day.date.month, day.date.day);
    for (final match in _wikilink.allMatches(content)) {
      final target = parseLinktext(match.group(1)!);
      final file = index.resolve(target.path, sourcePath: day.note.filePath);
      if (file != null && wishPaths.contains(file)) {
        scheduled.putIfAbsent(file, () => {}).add(date);
      }
    }
  }

  final trips = <WishlistTrip>[];
  for (final note in wishNotes) {
    final linked = <String, ListedPlace>{};
    final points = <WishlistPoint>[];
    final seenNames = <String>{};
    for (final line in note.rawContent.split('\n')) {
      final placeLinks = <String>[];
      for (final match in _wikilink.allMatches(line)) {
        final target = parseLinktext(match.group(1)!);
        if (!target.subpath.startsWith('#')) continue;
        final file = index.resolve(target.path, sourcePath: note.filePath);
        if (file == null) continue;
        final place = placesByFile[file]
            ?.where((t) => headingMatches(t.name, target.subpath.substring(1)))
            .firstOrNull;
        if (place == null) continue;
        placeLinks.add(match.group(0)!);
        if (linked.containsKey(place.identity)) continue;
        linked[place.identity] = place;
        final point = WishlistPoint(
          place.name,
          wikilink: buildPlaceWikilink(
            filePath: place.filePath,
            name: place.name,
            index: index,
          ),
        );
        // 前面已經用粗體寫過同一個名稱：換成有連結的
        final plain = points.indexWhere(
          (p) => p.wikilink == null && p.name == place.name,
        );
        if (plain >= 0) {
          points[plain] = point;
        } else {
          points.add(point);
        }
        seenNames.add(place.name);
      }
      final bold = _boldItem.firstMatch(line);
      // 粗體包著景點連結的，上面已經算過
      if (bold != null && !placeLinks.any(bold.group(1)!.contains)) {
        final name = bold
            .group(1)!
            .trim()
            .replaceAll(RegExp(r'[：:]+$'), '')
            .trim();
        if (name.isNotEmpty && seenNames.add(name)) {
          points.add(
            WishlistPoint(name, defaultChecked: !_notPointNames.contains(name)),
          );
        }
      }
    }
    trips.add(
      WishlistTrip(
        note: note,
        points: points,
        region: linked.isEmpty
            ? _regionLine.firstMatch(note.rawContent)?.group(1) ??
                  wishlistNoRegion
            : _regionOf(linked.values.toList()),
        scheduledDates: (scheduled[note.filePath]?.toList() ?? [])..sort(),
      ),
    );
  }
  trips.sort((a, b) {
    if (a.region != b.region) {
      if (a.region == wishlistNoRegion) return 1;
      if (b.region == wishlistNoRegion) return -1;
      return a.region.compareTo(b.region);
    }
    return a.note.filePath.compareTo(b.note.filePath);
  });
  return trips;
}

/// 景點最多的景點清單筆記標題；一樣多時取先出現的
String _regionOf(List<ListedPlace> places) {
  final counts = <String, int>{};
  for (final p in places) {
    counts[p.noteTitle] = (counts[p.noteTitle] ?? 0) + 1;
  }
  var best = places.first.noteTitle;
  for (final p in places) {
    if (counts[p.noteTitle]! > counts[best]!) best = p.noteTitle;
  }
  return best;
}

/// 依區域分組（保留 [trips] 的順序）；[onlyUnscheduled] 只留還沒排的
Map<String, List<WishlistTrip>> groupWishlistByRegion(
  List<WishlistTrip> trips, {
  bool onlyUnscheduled = false,
}) {
  final groups = <String, List<WishlistTrip>>{};
  for (final t in trips) {
    if (onlyUnscheduled && t.scheduled) continue;
    groups.putIfAbsent(t.region, () => []).add(t);
  }
  return groups;
}

/// 連到待選檔案的 wikilink：`[[檔名]]`；檔名同名時 `[[上層/檔名|檔名]]`
String wishlistTripWikilink(WishlistTrip trip, VaultLinkIndex index) {
  final filePath = trip.note.filePath;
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
  return linkpath == parts.last
      ? '[[$linkpath]]'
      : '[[$linkpath|${parts.last}]]';
}

/// 把待選行程排進這一天：在最後一個最上層項目後面加一行 [fileLink]（連回原檔），
/// 底下縮排 [placeLinks]（勾選要帶的景點，當天地圖與代購提醒才抓得到）。
DayBody addWishlistToDayBody(
  DayBody body,
  String fileLink,
  List<String> placeLinks,
) {
  final after = body.lastUnitStart;
  final added = body.insertItemAfter(after, fileLink);
  if (placeLinks.isEmpty) return added;
  final at = body.insertedIndex(after);
  final parent = added.blocks[at];
  final childIndent = '${parent.indent}${added.indentUnit}';
  return added.replaceChildren(at, [
    for (final link in placeLinks) '$childIndent${parent.marker}$link',
  ]);
}

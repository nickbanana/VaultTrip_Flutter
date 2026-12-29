import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../l10n/active_l10n.dart';
import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../../utils/date_format.dart';
import '../itinerary/day_places.dart';
import '../itinerary/day_sections.dart';
import '../itinerary/note_shopping.dart';
import '../itinerary/wishlist.dart';
import '../schema/day_body.dart';
import '../schema/day_patcher.dart';
import '../schema/day_structure.dart';
import '../schema/place_locator.dart';
import '../schema/schema_change.dart';
import '../schema/section_patcher.dart';
import '../schema/stay_list.dart';
import '../wikilink/wikilink_resolver.dart';
import 'ai_link.dart';
import 'ai_mask.dart';
import 'ai_segment.dart';

/// 組出內容要用到的旅途資料
@immutable
class AiVaultData {
  final List<ParsedNote> notes;

  /// 路徑 → 檔案原文。一般筆記沒放時用 [GenericNote.rawContent]，
  /// 但它的換行已經統一成 `\n`，要寫回的話一定要放
  final Map<String, String> contents;
  final VaultSchema schema;
  final VaultLinkIndex index;

  /// 待選資料夾；沒有為 null
  final String? wishlistFolder;

  const AiVaultData({
    required this.notes,
    required this.contents,
    required this.schema,
    required this.index,
    this.wishlistFolder,
  });

  /// [note] 的原文；讀不到為 null
  String? contentOf(ParsedNote note) =>
      contents[note.filePath] ?? (note is GenericNote ? note.rawContent : null);

  /// [note] 的所有文字區塊
  List<TextSection> sectionsOf(ParsedNote note) {
    final content = contentOf(note);
    return content == null
        ? const []
        : findTextSections(
            content,
            schema,
            note: note is LocationNote
                ? SchemaNoteKind.placeList
                : SchemaNoteKind.itinerary,
          );
  }

  /// 可以和 AI 來回的區塊。一般筆記只有獨立代購清單的代購區塊，
  /// 委託人名單、日記這類不給也不收。
  List<TextSection> sharableSectionsOf(ParsedNote note) => [
    for (final s in sectionsOf(note))
      if (note is! GenericNote || s.heading == schema.itinerary.shoppingHeading)
        s,
  ];
}

/// 送出前可以選的項目。沒有「不含某些內容」：寫回是整段取代，少給的會被當成刪掉。
@immutable
class AiExportOptions {
  final bool hideBookingCodes, hideClients;

  /// 附上單日引用景點的地址與備註（只供參考）
  final bool includePlaceRefs;

  /// 附上當天的住宿與寫到那天的航班、交通等區塊（只供參考）
  final bool includeDayInfo;

  const AiExportOptions({
    this.hideBookingCodes = true,
    this.hideClients = true,
    this.includePlaceRefs = true,
    this.includeDayInfo = true,
  });

  AiExportOptions copyWith({
    bool? hideBookingCodes,
    bool? hideClients,
    bool? includePlaceRefs,
    bool? includeDayInfo,
  }) => AiExportOptions(
    hideBookingCodes: hideBookingCodes ?? this.hideBookingCodes,
    hideClients: hideClients ?? this.hideClients,
    includePlaceRefs: includePlaceRefs ?? this.includePlaceRefs,
    includeDayInfo: includeDayInfo ?? this.includeDayInfo,
  );
}

/// 要給 AI 的內容
@immutable
class AiExport {
  final String text;

  /// 畫面上的摘要，例如 `3/12（五）`、`待辦事項`。跟介面語言走；[text] 固定繁中
  final List<String> titles;

  /// 找到幾處訂房代碼、委託人（不管有沒有隱藏）
  final int bookingCodes, clients;

  /// 找不到、或同名而分不出是哪一個的資料，顯示在畫面上，跟介面語言走
  final List<String> missing;

  const AiExport({
    required this.text,
    required this.titles,
    required this.bookingCodes,
    required this.clients,
    required this.missing,
  });
}

/// 依 [requests] 組出要給 AI 的文字，[reminder] 放在最前面。
/// [AiGuideRequest] 不在這裡處理。
AiExport buildAiExport({
  required AiVaultData data,
  required List<AiRequest> requests,
  AiExportOptions options = const AiExportOptions(),
  required String reminder,
}) {
  final builder = _Builder(data, options);
  for (final request in requests) {
    builder.add(request);
  }
  return builder.build(reminder);
}

/// 分享成檔案時的檔名。只用日期或固定的名稱，不放筆記或景點的名稱：
/// 名稱裡可能有要隱藏的代碼。
String aiFileName(List<AiRequest> requests) {
  String date(DateTime d) => '${d.month}-${d.day}';
  final data = requests.where((r) => r is! AiGuideRequest).toList();
  final days = data.whereType<AiDays>().firstOrNull;
  final label = switch (data) {
    _ when days != null =>
      days.from == days.to
          ? date(days.from)
          : '${date(days.from)}到${date(days.to)}',
    [AiIndex()] => '旅途總覽',
    [] => '給AI的規則',
    _ => '旅途資料',
  };
  return '蕉遊-$label.md';
}

const String _ambiguous = '同名的有兩個以上，分不出是哪一個';

const String _weekdays = '一二三四五六日';

String _shortDate(DateTime d) => '${d.month}/${d.day}';

/// `3/12（五）`
String aiDayTitle(DateTime d) =>
    '${_shortDate(d)}（${_weekdays[d.weekday - 1]}）';

class _Day {
  final DateTime date;
  final ParsedNote note;
  final DayBlock block;
  const _Day(this.date, this.note, this.block);
}

class _Builder {
  final AiVaultData data;
  final AiExportOptions options;

  final _parts = <String>[];
  final _titles = <String>[];
  final _missing = <String>[];
  var _codes = 0, _clients = 0;

  /// 各天引用的景點，全部的天都輸出後才附上，同一個只寫一次
  final _placeRefs = <String, ListedPlace>{};

  /// 要了哪些天（有內容的）
  final _sentDays = <DateTime>{};

  /// 已經整段輸出的區塊（段落名稱），參考裡不再重複
  final _sentSections = <String>{};

  _Builder(this.data, this.options);

  VaultSchema get _schema => data.schema;

  late final List<ParsedNote> _notes = [...data.notes]
    ..sort((a, b) => a.filePath.compareTo(b.filePath));

  late final PlaceLookup _lookup = buildPlaceLookup(
    notes: data.notes,
    schema: _schema,
    index: data.index,
  );

  late final List<ListedPlace> _places = [
    for (final note in _notes.whereType<LocationNote>())
      ...listedPlacesOf(note, _schema),
  ];

  /// 有日期的單日，依日期、再依筆記路徑排序
  late final List<_Day> _days = () {
    final days = <_Day>[];
    for (final note in _notes.whereType<ItineraryNote>()) {
      final content = data.contentOf(note);
      if (content == null) continue;
      for (final block in findDayBlocks(content, _schema)) {
        final date = dayDateOf(block.data, _schema.dayItem);
        if (date != null) days.add(_Day(date, note, block));
      }
    }
    return days..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.note.filePath.compareTo(b.note.filePath);
    });
  }();

  /// 景點 → 排在哪幾天
  late final Map<String, Set<DateTime>> _scheduled = () {
    final result = <String, Set<DateTime>>{};
    for (final day in _days) {
      for (final place in _placesIn(day)) {
        result.putIfAbsent(place.identity, () => {}).add(day.date);
      }
    }
    return result;
  }();

  late final List<WishlistTrip> _wishes = data.wishlistFolder == null
      ? const []
      : collectWishlist(
          notes: data.notes,
          schema: _schema,
          index: data.index,
          folder: data.wishlistFolder!,
        );

  Iterable<ListedPlace> _placesIn(_Day day) sync* {
    for (final m in wikilinkPattern.allMatches(day.block.raw)) {
      final place = _lookup(
        parseLinktext(m.group(1)!),
        sourcePath: day.note.filePath,
      );
      if (place != null) yield place;
    }
  }

  AiExport build(String reminder) {
    if (options.includeDayInfo && _sentDays.isNotEmpty) {
      final info = _dayInfo();
      if (info.isNotEmpty) {
        _parts.add(
          wrapReference(
            '當天的其他資訊',
            '要修改某一塊：把它的 `k=…` 接在 $aiLinkBase# 後面，給我連結。\n\n$info',
          ),
        );
      }
    }
    if (options.includePlaceRefs && _placeRefs.isNotEmpty) {
      _parts.add(
        wrapReference('景點', _placeRefs.values.map(_placeLine).join('\n')),
      );
    }
    return AiExport(
      text: [reminder, ..._parts].join('\n\n'),
      titles: _titles,
      bookingCodes: _codes,
      clients: _clients,
      missing: _missing,
    );
  }

  void add(AiRequest request) {
    switch (request) {
      case AiIndex():
        _addIndex();
      case AiDays(:final from, :final to):
        _addDays(from, to);
      case AiSection(:final note, :final heading):
        _addSection(note, heading);
      case AiTodos():
        _addAll(
          '待辦事項',
          activeL10n.todoSectionTitle,
          _todoNotes,
          _schema.itinerary.todoHeading,
        );
      case AiShopping():
        _addAll(
          '代購',
          activeL10n.aiTitleShopping,
          _shoppingNotes,
          _schema.itinerary.shoppingHeading,
        );
      case AiStays():
        _addAll(
          '住宿',
          activeL10n.aiTitleStays,
          _stayNotes,
          _schema.itinerary.stayHeading,
        );
      case AiPlaces(:final list, :final unscheduled):
        _addPlaces(list, unscheduled);
      case AiPlace(:final list, :final name):
        _addPlace(list, name);
      case AiWishlist():
        _addWishlist();
      case AiWish(:final name):
        _addWish(name);
      case AiCode():
        _addCode(request);
      case AiGuideRequest():
        break;
    }
  }

  /// [what] 寫進給 AI 的文字；[shown] 是畫面上的說法，不給就和 [what] 一樣
  void _notFound(String what, {String reason = '找不到', String? shown}) {
    _missing.add(shown ?? what);
    _parts.add('$reason：$what');
  }

  String _mask(String raw) {
    final masked = maskFields(
      raw,
      hideBookingCodes: options.hideBookingCodes,
      hideClients: options.hideClients,
    );
    _codes += masked.bookingCodes;
    _clients += masked.clients;
    return masked.text;
  }

  void _segment(ParsedNote note, String target, String raw) => _parts.add(
    '筆記：${aiNoteName(note.filePath)}\n'
    '${wrapSegment(target: target, raw: raw, shown: _mask(raw))}',
  );

  /// [name] 指的筆記：完整路徑優先，沒有就用檔名找（剛好一份才算）；
  /// 都沒有就去掉聊天文字黏上來的標點再試
  T? _find<T extends ParsedNote>(String name) {
    for (final wanted in {name, name.replaceFirst(aiLinkTail, '')}) {
      final candidates = _notes.whereType<T>();
      final exact = candidates
          .where((n) => aiNoteName(n.filePath) == wanted)
          .firstOrNull;
      if (exact != null) return exact;
      final byName = candidates
          .where((n) => p.posix.basename(aiNoteName(n.filePath)) == wanted)
          .toList();
      if (byName.length == 1) return byName.single;
    }
    return null;
  }

  // ---- 單日 ----

  void _addDays(DateTime from, DateTime to) {
    String shown(DateTime d) => shortDateWithWeekday(activeL10n, d);
    _titles.add(from == to ? shown(from) : '${shown(from)}–${shown(to)}');
    for (
      var date = from;
      !date.isAfter(to);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final found = _days.where((d) => d.date == date).toList();
      if (found.isEmpty) _notFound(aiDate(date), reason: '還沒有這天');
      if (found.isNotEmpty) _sentDays.add(date);
      for (final day in found) {
        _segment(day.note, dayTarget(date), day.block.raw);
        for (final place in _placesIn(day)) {
          _placeRefs.putIfAbsent(place.identity, () => place);
        }
      }
    }
  }

  /// 各行程筆記的文字區塊裡和要的那幾天有關的項目（待辦與代購另外要）。
  /// 住宿看入住到退房，其他看有沒有寫到日期。整份筆記都在要的日期內時
  /// （一天一個檔案），沒寫日期的區塊也算。
  String _dayInfo() {
    final skipped = {
      _schema.itinerary.todoHeading,
      _schema.itinerary.shoppingHeading,
    };
    final parts = <String>[];
    for (final note in _notes.whereType<ItineraryNote>()) {
      final noteDays = _days.where((d) => d.note == note);
      final wholeNote =
          noteDays.isNotEmpty &&
          noteDays.every((d) => _sentDays.contains(d.date));
      for (final section in _sectionsOf(note)) {
        final heading = section.heading;
        final target = sectionTarget(note.filePath, heading);
        if (skipped.contains(heading) || _sentSections.contains(target)) {
          continue;
        }
        final body = sectionBodyOf(section).trim();
        final text = _relevant(
          body,
          isStay: heading == _schema.itinerary.stayHeading,
        );
        final shown = text.isEmpty && wholeNote ? body : text;
        if (shown.isEmpty) continue;
        final name = aiNoteName(note.filePath);
        parts.add(
          '${_coded(heading, AiSection(name, heading))}｜筆記：$name\n'
          '${_mask(shown)}',
        );
      }
    }
    return parts.join('\n\n');
  }

  /// 區塊 [body] 裡和要的那幾天有關的最上層項目（連同子項目）
  String _relevant(String body, {required bool isStay}) {
    final parsed = DayBody.parse(body);
    final picked = <String>[];
    for (var i = 0; i < parsed.blocks.length; i++) {
      if (!parsed.blocks[i].isItem || parsed.depthOf(i) != 0) continue;
      final unit = [
        for (var j = i; j < parsed.unitEnd(i); j++) ...parsed.blocks[j].lines,
      ].join('\n').trimRight();
      final stays = isStay ? staysOfSection(unit) : const <Stay>[];
      // 有入住日的住宿只看住不住，不看取消期限等其他日期
      final dated = stays.any((s) => s.checkIn != null);
      final related = _sentDays.any(
        (date) => dated
            ? stays.any((s) => s.coversNight(date) || _isDay(s.checkOut, date))
            : linesMentioning(unit, date) != null,
      );
      if (related) picked.add(unit);
    }
    return picked.join('\n');
  }

  bool _isDay(DateTime? at, DateTime date) =>
      at != null && DateTime(at.year, at.month, at.day) == date;

  // ---- 文字區塊 ----

  List<TextSection> _sectionsOf(ParsedNote note) => data.sectionsOf(note);

  void _addSection(String noteName, String heading) {
    final note = _find<ParsedNote>(noteName);
    if (note == null) return _notFound('$noteName#$heading');
    final sections = data.sharableSectionsOf(note);
    for (final wanted in {heading, heading.replaceFirst(aiLinkTail, '')}) {
      final found = sections.where((s) => s.heading == wanted).toList();
      if (found.isEmpty) continue;
      if (found.length > 1) {
        return _notFound('$noteName#$wanted', reason: _ambiguous);
      }
      _titles.add(wanted);
      _sentSections.add(sectionTarget(note.filePath, wanted));
      return _segment(
        note,
        sectionTarget(note.filePath, wanted),
        found.single.raw,
      );
    }
    _notFound('$noteName#$heading');
  }

  List<ParsedNote> _notesWithSection(
    Iterable<ParsedNote> notes,
    String? heading,
  ) => [
    for (final note in notes)
      if (_sectionsOf(note).any((s) => s.heading == heading)) note,
  ];

  List<ParsedNote> get _todoNotes => _notesWithSection(
    _notes.whereType<ItineraryNote>(),
    _schema.itinerary.todoHeading,
  );

  List<ParsedNote> get _stayNotes => _notesWithSection(
    _notes.whereType<ItineraryNote>(),
    _schema.itinerary.stayHeading,
  );

  List<ParsedNote> get _shoppingNotes => _notesWithSection([
    ..._notes.whereType<ItineraryNote>(),
    ...shoppingNotes(_notes, _schema),
  ], _schema.itinerary.shoppingHeading);

  void _addAll(
    String title,
    String shown,
    List<ParsedNote> notes,
    String? heading,
  ) {
    if (heading == null || notes.isEmpty) return _notFound(title, shown: shown);
    for (final note in notes) {
      _addSection(aiNoteName(note.filePath), heading);
    }
    // 每份筆記各加了一次區塊標題，畫面上只要一個
    _titles
      ..removeWhere((t) => t == heading)
      ..add(shown);
  }

  // ---- 景點 ----

  /// 列表裡的一個欄位：隱藏代碼、併成一行。要一個一個隱藏，
  /// 整行一起會把代碼後面的欄位也藏掉。
  String _oneLine(String? text) => _mask(
    text ?? '',
  ).split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).join(' / ');

  /// 列表裡的連結；名稱裡有代碼時只留隱藏後的文字，網址會帶出原文
  String _link(String text, AiRequest request) {
    final shown = _oneLine(text);
    return shown == text ? '[$text](${buildAiLink([request])})' : shown;
  }

  /// 一行一個景點。座標、預算等完整欄位要用 `place=` 拿。
  String _placeLine(ListedPlace place) {
    final days = (_scheduled[place.identity]?.toList() ?? [])..sort();
    final address = _oneLine(place.view.address);
    final note = _oneLine(place.view.note);
    return [
      '- ${_oneLine(place.name)}',
      place.section,
      if (address.isNotEmpty) address,
      if (note.isNotEmpty) '備註：$note',
      if (place.view.reserved) '已預約',
      if (days.isNotEmpty) '排在 ${days.map(_shortDate).join('、')}',
    ].join('｜');
  }

  void _addPlaces(String? listName, bool unscheduled) {
    final List<LocationNote> lists;
    if (listName == null) {
      lists = _notes.whereType<LocationNote>().toList();
      if (lists.isEmpty) {
        return _notFound('景點清單', shown: activeL10n.aiTitlePlaceLists);
      }
    } else {
      final list = _find<LocationNote>(listName);
      if (list == null) return _notFound(listName);
      lists = [list];
    }
    for (final list in lists) {
      final name = aiNoteName(list.filePath);
      final title = unscheduled ? '景點 $name，還沒排的' : '景點 $name';
      final lines = [
        for (final place in _places)
          if (place.filePath == list.filePath &&
              !(unscheduled && _scheduled.containsKey(place.identity)))
            _placeLine(place),
      ];
      _titles.add(
        unscheduled
            ? activeL10n.aiTitlePlacesUnscheduled(name)
            : activeL10n.aiTitlePlaces(name),
      );
      _parts.add(
        wrapReference(
          title,
          [
            if (lines.isEmpty) '（沒有）' else ...lines,
            '要完整欄位或要修改：$aiLinkBase#place=$name%23景點名稱',
          ].join('\n'),
        ),
      );
    }
  }

  void _addPlace(String listName, String name) {
    final list = _find<LocationNote>(listName);
    final content = list == null ? null : data.contentOf(list);
    if (list == null || content == null) {
      return _notFound('$listName#$name');
    }
    final blocks = findPlaceBlocks(content, _schema);
    final nameKey = _schema.placeItem.roles[ItemRole.name]?.first;
    for (final wanted in {name, name.replaceFirst(aiLinkTail, '')}) {
      final found = blocks
          .where((b) => '${b.data[nameKey] ?? ''}'.trim() == wanted.trim())
          .toList();
      if (found.isEmpty) continue;
      if (found.length > 1) {
        return _notFound('$listName#$wanted', reason: _ambiguous);
      }
      _titles.add(wanted);
      return _segment(
        list,
        placeTarget(list.filePath, wanted),
        found.single.raw,
      );
    }
    _notFound('$listName#$name');
  }

  // ---- 待選行程 ----

  String _wishLine(
    WishlistTrip trip,
    String Function(String text, AiRequest request) refer,
  ) => [
    '- ${refer(trip.title, AiWish(trip.title))}',
    '區域：${_oneLine(trip.region)}',
    if (trip.points.isNotEmpty)
      trip.points.map((x) => _oneLine(x.name)).join('、'),
    if (trip.scheduled) '已排 ${trip.scheduledDates.map(_shortDate).join('、')}',
  ].join('｜');

  void _addWishlist() {
    _titles.add(activeL10n.wishlistTitle);
    _parts.add(
      wrapReference(
        '待選行程',
        _wishes.isEmpty
            ? '（沒有）'
            : _wishes.map((t) => _wishLine(t, _link)).join('\n'),
      ),
    );
  }

  void _addWish(String name) {
    for (final wanted in {name, name.replaceFirst(aiLinkTail, '')}) {
      final found = _wishes.where((w) => w.title == wanted).toList();
      if (found.isEmpty) continue;
      if (found.length > 1) {
        return _notFound(
          '待選行程 $wanted',
          reason: _ambiguous,
          shown: '${activeL10n.wishlistTitle} $wanted',
        );
      }
      _titles.add(wanted);
      return _segment(
        found.single.note,
        wishTarget(wanted),
        found.single.note.rawContent.trimRight(),
      );
    }
    _notFound('待選行程 $name', shown: '${activeL10n.wishlistTitle} $name');
  }

  // ---- 總覽 ----

  /// 總覽裡可以用代號要的項目。同一個代號有兩個以上就是剛好重複
  late final Map<String, Set<AiRequest>> _byCode = () {
    final result = <String, Set<AiRequest>>{};
    void put(AiRequest r) => (result[aiCodeOf(r)] ??= {}).add(r);
    for (final note in _notes) {
      final name = aiNoteName(note.filePath);
      if (note is! GenericNote) {
        for (final h in _headingsOf(note)) {
          put(AiSection(name, h));
        }
      }
      if (note is LocationNote) put(AiPlaces(list: name));
    }
    for (final trip in _wishes) {
      put(AiWish(trip.title));
    }
    return result;
  }();

  void _addCode(AiCode request) {
    final found = _byCode[request.code] ?? const {};
    if (found.length != 1) {
      return _notFound(
        '代號 ${request.code}（名稱可能改過，請重新提供總覽）',
        shown: activeL10n.aiMissingCode(request.code),
      );
    }
    add(switch (found.single) {
      AiPlaces(:final list) => AiPlaces(
        list: list,
        unscheduled: request.unscheduled,
      ),
      final other => other,
    });
  }

  /// `名稱 k=3f9a1c`。名稱裡有隱藏的代碼時只留隱藏後的文字；
  /// 代號剛好重複時改附完整連結。
  String _coded(String text, AiRequest request) {
    final shown = _oneLine(text);
    if (shown != text) return shown;
    final code = aiCodeOf(request);
    if (_byCode[code]?.length == 1) return '$text k=$code';
    // 區塊的連結還帶著筆記名稱，也不能有隱藏的代碼
    final whole = Uri.decodeComponent('$request');
    return _oneLine(whole) == whole ? _link(text, request) : text;
  }

  /// [note] 可以單獨要的區塊標題（同名兩個以上分不出來，不列）
  List<String> _headingsOf(ParsedNote note) => [
    for (final h in {for (final s in _sectionsOf(note)) s.heading})
      if (_countOf(note, h) == 1) h,
  ];

  /// [note] 有哪些天，連續的併成一段，寫法可以直接放進連結：
  /// `day=2027-03-12..2027-03-15（五–一）`
  String _dayRanges(ParsedNote note) {
    final dates = {
      for (final d in _days)
        if (d.note == note) d.date,
    }.toList();
    String weekday(DateTime d) => _weekdays[d.weekday - 1];
    final ranges = <String>[];
    for (var i = 0; i < dates.length;) {
      final from = dates[i];
      var count = 1;
      while (i + count < dates.length &&
          count < aiMaxDays &&
          dates[i + count] ==
              DateTime(from.year, from.month, from.day + count)) {
        count++;
      }
      final to = dates[i + count - 1];
      ranges.add(
        '${AiDays(from, to)}'
        '（${from == to ? weekday(from) : '${weekday(from)}–${weekday(to)}'}）',
      );
      i += count;
    }
    return ranges.join('、');
  }

  void _addIndex() {
    /// `- 筆記｜…｜區塊 k=…、區塊 k=…`
    String noteLine(ParsedNote note, String head, String detail) {
      final name = aiNoteName(note.filePath);
      return [
        '- $head',
        if (detail.isNotEmpty) detail,
        if (_headingsOf(note) case final all when all.isNotEmpty)
          all.map((h) => _coded(h, AiSection(name, h))).join('、'),
      ].join('｜');
    }

    final all = [
      if (_todoNotes.isNotEmpty) '`todos`（全部待辦）',
      if (_stayNotes.isNotEmpty) '`stays`（全部住宿）',
      if (_shoppingNotes.isNotEmpty) '`shopping`（全部代購）',
    ].join('、');
    final itineraries = _notes.whereType<ItineraryNote>();
    final lists = _notes.whereType<LocationNote>();
    final lines = <String>[
      '要某一項：給我連結，把下面的 `k=…`、`day=…`${all.isEmpty ? '' : ' 或 $all'} '
          '接在 $aiLinkBase# 後面，可用 & 合併。代號照抄，不要自己編。',
      '',
      '## 行程',
      for (final note in itineraries)
        noteLine(note, _oneLine(aiNoteName(note.filePath)), _dayRanges(note)),
      if (_days.isEmpty) '（還沒有任何一天）',
      if (lists.isNotEmpty) ...['', '## 景點清單（加 &unscheduled 只看還沒排的）'],
      for (final list in lists)
        noteLine(
          list,
          _coded(
            aiNoteName(list.filePath),
            AiPlaces(list: aiNoteName(list.filePath)),
          ),
          '${_places.where((x) => x.filePath == list.filePath).length} 個景點',
        ),
      if (_wishes.isNotEmpty) ...['', '## 待選行程'],
      for (final trip in _wishes) _wishLine(trip, _coded),
    ];
    _titles.add(activeL10n.aiTitleOverview);
    _parts.add(wrapReference('旅途總覽', lines.join('\n')));
  }

  int _countOf(ParsedNote note, String heading) =>
      _sectionsOf(note).where((s) => s.heading == heading).length;
}

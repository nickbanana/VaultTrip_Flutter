import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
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

  /// 畫面上的摘要，例如 `3/12（五）`、`待辦事項`
  final List<String> titles;

  /// 找到幾處訂房代碼、委託人（不管有沒有隱藏）
  final int bookingCodes, clients;

  /// 找不到、或同名而分不出是哪一個的資料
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
      if (info.isNotEmpty) _parts.add(wrapReference('當天的其他資訊', info));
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
        _addAll('待辦事項', _todoNotes, _schema.itinerary.todoHeading);
      case AiShopping():
        _addAll('代購', _shoppingNotes, _schema.itinerary.shoppingHeading);
      case AiStays():
        _addAll('住宿', _stayNotes, _schema.itinerary.stayHeading);
      case AiPlaces(:final list, :final unscheduled):
        _addPlaces(list, unscheduled);
      case AiPlace(:final list, :final name):
        _addPlace(list, name);
      case AiWishlist():
        _addWishlist();
      case AiWish(:final name):
        _addWish(name);
      case AiGuideRequest():
        break;
    }
  }

  void _notFound(String what, [String reason = '找不到']) {
    _missing.add(what);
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
    _titles.add(
      from == to ? aiDayTitle(from) : '${aiDayTitle(from)}–${aiDayTitle(to)}',
    );
    for (
      var date = from;
      !date.isAfter(to);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final found = _days.where((d) => d.date == date).toList();
      if (found.isEmpty) _notFound(aiDate(date), '還沒有這天');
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
          '${_link(heading, AiSection(name, heading))}｜筆記：$name\n'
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
        return _notFound('$noteName#$wanted', '同名的有兩個以上，分不出是哪一個');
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

  void _addAll(String title, List<ParsedNote> notes, String? heading) {
    if (heading == null || notes.isEmpty) return _notFound(title);
    for (final note in notes) {
      _addSection(aiNoteName(note.filePath), heading);
    }
    // 每份筆記各加了一次區塊標題，畫面上只要一個
    _titles
      ..removeWhere((t) => t == heading)
      ..add(title);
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
      if (lists.isEmpty) return _notFound('景點清單');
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
      _titles.add(title);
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
        return _notFound('$listName#$wanted', '同名的有兩個以上，分不出是哪一個');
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

  String _wishLine(WishlistTrip trip) => [
    '- ${_link(trip.title, AiWish(trip.title))}',
    '區域：${_oneLine(trip.region)}',
    if (trip.points.isNotEmpty)
      trip.points.map((x) => _oneLine(x.name)).join('、'),
    if (trip.scheduled) '已排 ${trip.scheduledDates.map(_shortDate).join('、')}',
  ].join('｜');

  void _addWishlist() {
    _titles.add('待選行程');
    _parts.add(
      wrapReference(
        '待選行程',
        _wishes.isEmpty ? '（沒有）' : _wishes.map(_wishLine).join('\n'),
      ),
    );
  }

  void _addWish(String name) {
    for (final wanted in {name, name.replaceFirst(aiLinkTail, '')}) {
      final found = _wishes.where((w) => w.title == wanted).toList();
      if (found.isEmpty) continue;
      if (found.length > 1) {
        return _notFound('待選行程 $wanted', '同名的有兩個以上，分不出是哪一個');
      }
      _titles.add(wanted);
      return _segment(
        found.single.note,
        wishTarget(wanted),
        found.single.note.rawContent.trimRight(),
      );
    }
    _notFound('待選行程 $name');
  }

  // ---- 總覽 ----

  void _addIndex() {
    final lines = <String>[
      '## 行程',
      for (final day in _days)
        '- ${_link('${aiDate(day.date)}（${_weekdays[day.date.weekday - 1]}）', AiDays(day.date, day.date))}'
            '｜${aiNoteName(day.note.filePath)}',
      if (_days.isEmpty) '（還沒有任何一天）',
    ];

    final sections = [
      for (final note in _notes)
        if (note is! GenericNote)
          (note, {for (final s in _sectionsOf(note)) s.heading}),
    ];
    lines.addAll([
      '',
      '## 文字區塊',
      for (final (note, headings) in sections)
        if (headings.isNotEmpty)
          '- ${aiNoteName(note.filePath)}：'
              '${headings.where((h) => _countOf(note, h) == 1).map((h) => _link(h, AiSection(aiNoteName(note.filePath), h))).join('、')}',
      if (_todoNotes.isNotEmpty) '- ${_link('全部待辦', const AiTodos())}',
      if (_stayNotes.isNotEmpty) '- ${_link('全部住宿', const AiStays())}',
      if (_shoppingNotes.isNotEmpty) '- ${_link('全部代購', const AiShopping())}',
    ]);

    final lists = _notes.whereType<LocationNote>();
    if (lists.isNotEmpty) {
      lines.addAll(['', '## 景點清單']);
      for (final list in lists) {
        final name = aiNoteName(list.filePath);
        final count = _places.where((x) => x.filePath == list.filePath).length;
        lines.add(
          '- ${_link(name, AiPlaces(list: name))}：$count 個景點，'
          '${_link('只看還沒排的', AiPlaces(list: name, unscheduled: true))}',
        );
      }
    }
    if (_wishes.isNotEmpty) {
      lines.addAll(['', '## 待選行程', ..._wishes.map(_wishLine)]);
    }
    _titles.add('旅途總覽');
    _parts.add(wrapReference('旅途總覽', lines.join('\n')));
  }

  int _countOf(ParsedNote note, String heading) =>
      _sectionsOf(note).where((s) => s.heading == heading).length;
}

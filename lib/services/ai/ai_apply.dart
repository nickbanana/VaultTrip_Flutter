import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../itinerary/departure_todo.dart';
import '../itinerary/wishlist.dart';
import '../itinerary/wishlist_return.dart';
import '../schema/day_body.dart';
import '../schema/day_patcher.dart';
import '../schema/day_structure.dart';
import '../schema/item_draft.dart';
import '../schema/line_patterns.dart';
import '../schema/place_inserter.dart';
import '../schema/place_locator.dart';
import '../schema/place_patcher.dart';
import '../schema/schema_change.dart';
import '../schema/schema_parser.dart';
import '../schema/section_patcher.dart';
import '../schema/todo_list.dart';
import '../storage/new_note.dart';
import '../storage/place_list_creator.dart';
import 'ai_diff.dart';
import 'ai_export.dart';
import 'ai_mask.dart';
import 'ai_reply.dart';
import 'ai_segment.dart';

enum AiChangeState {
  /// 可以套用
  ready,

  /// 和現在的內容一樣
  unchanged,

  /// 不能套用，原因在 [AiChange.problem]
  blocked,
}

/// 新增的內容放哪裡；沒選的部分用預設
@immutable
class AiPlacement {
  /// 放進這份行程筆記或景點清單
  final String? notePath;

  /// 或建立新筆記（檔名，不含 `.md`）
  final String? newFileStem;

  /// 新景點的類別（區塊標題）
  final String? placeSection;

  const AiPlacement({this.notePath, this.newFileStem, this.placeSection});
}

/// 一段修改檢查後的結果，給畫面顯示
@immutable
class AiChange {
  final AiReplySegment segment;

  /// `3/12（五）`、`🛏️ 住宿`、`淺草寺`
  final String title;

  /// 會寫到哪個檔案；不能套用時可能為 null
  final String? notePath;
  final AiChangeState state;
  final String? problem;

  /// 要人確認的事；有的話預設不勾
  final List<String> warnings;

  /// 不影響勾選的說明
  final List<String> notes;

  /// 逐行差異；訂房代碼與委託人已經換成代號
  final List<AiDiffLine> diff;

  /// 新增的內容目前放哪裡；不是新增為 null
  final AiPlacement? placement;

  /// 新的一天可以放進哪些行程筆記；新景點的清單還不存在時，可以改放進哪些清單。
  /// [sectionOptions] 是新景點可以放哪些類別
  final List<String> noteOptions, sectionOptions;

  const AiChange({
    required this.segment,
    required this.title,
    required this.state,
    this.notePath,
    this.problem,
    this.warnings = const [],
    this.notes = const [],
    this.diff = const [],
    this.placement,
    this.noteOptions = const [],
    this.sectionOptions = const [],
  });

  /// 預設要不要勾
  bool get selectedByDefault =>
      state == AiChangeState.ready && warnings.isEmpty;
}

/// 套用後的檔案：路徑 → 全文
typedef AiFiles = ({Map<String, String> updated, Map<String, String> created});

/// 檢查 AI 回傳的每一段。[selected] 是勾選的段落（影響「提醒還沒改」的說明），
/// null 用各段的預設。
List<AiChange> reviewAiReply(
  AiVaultData data,
  List<AiReplySegment> segments, {
  Map<int, AiPlacement> placements = const {},
  Set<int>? selected,
}) {
  final planner = _Planner.of(data);
  final plans = [
    for (var i = 0; i < segments.length; i++)
      planner.plan(segments[i], placements[i]),
  ];
  final chosen =
      selected ??
      {
        for (var i = 0; i < plans.length; i++)
          if (plans[i].change.selectedByDefault) i,
      };
  return [
    for (var i = 0; i < plans.length; i++)
      plans[i].withNotes(
        planner.staleDepartures(plans[i], [
          for (var j = 0; j < plans.length; j++)
            if (chosen.contains(j)) plans[j],
        ]),
      ),
  ];
}

/// 算出套用 [selected] 之後的檔案；同一個檔案的幾段合成一份。
/// 有任何一段不能套用就丟 [StateError]，沒有變動的段落略過。
AiFiles buildAiFiles(
  AiVaultData data,
  List<AiReplySegment> segments, {
  required Set<int> selected,
  Map<int, AiPlacement> placements = const {},
}) {
  final planner = _Planner.of(data);
  final updated = <String, String>{};
  final created = <String, String>{};
  // 要放在同一份新筆記的幾段：預定的路徑 → 實際建立的路徑
  final shared = <String, String>{};
  for (var i = 0; i < segments.length; i++) {
    if (!selected.contains(i)) continue;
    final plan = planner.plan(segments[i], placements[i]);
    switch (plan.change.state) {
      case AiChangeState.unchanged:
        continue;
      case AiChangeState.blocked:
        throw StateError('${plan.change.title}：${plan.change.problem}');
      case AiChangeState.ready:
        break;
    }
    final path = plan.change.notePath!;
    if (plan.creates && shared[path] != null) {
      created[shared[path]!] = plan.edit(created[shared[path]!]!);
    } else if (plan.creates) {
      final free = availablePath(path, {
        ...planner.existingPaths,
        ...created.keys,
      }, separator: plan.separator);
      created[free] = plan.edit('');
      if (plan.joins) shared[path] = free;
    } else {
      updated[path] = plan.edit(updated[path] ?? planner.contentAt(path)!);
    }
  }
  updated.forEach((path, content) {
    if (!planner.keepsKind(path, content)) {
      throw StateError('套用後 app 會認不得「$path」');
    }
  });
  return (updated: updated, created: created);
}

/// [path] 沒人用就用它，有人用就在檔名後面加 [separator] 與數字
String availablePath(
  String path,
  Iterable<String> existing, {
  String separator = '',
}) {
  final taken = {for (final e in existing) e.toLowerCase()};
  final stem = aiNoteName(path);
  var candidate = path;
  for (var n = 2; taken.contains(candidate.toLowerCase()); n++) {
    candidate = '$stem$separator$n.md';
  }
  return candidate;
}

/// 不能套用；訊息直接給人看
class _Blocked implements Exception {
  final String message;
  const _Blocked(this.message);
}

/// 一段修改：給人看的結果，加上怎麼改檔案
class _Plan {
  final AiChange change;

  /// 對檔案全文的修改；建立新檔案時傳入空字串
  final String Function(String content) edit;

  /// 建立新檔案，路徑是 [AiChange.notePath]（同名時加 [separator] 與數字）
  final bool creates;
  final String separator;

  /// 路徑相同的幾段放進同一份新檔案（同一份新景點清單的幾個景點），而不是各建一份
  final bool joins;

  /// 單日修改前後的內容，檢查出門提醒用；不是單日為 null
  final ({ParsedNote note, DateTime date, String before, String after})? day;

  /// 改的是哪份筆記的待辦、改完的內容；不是待辦區塊為 null
  final ({String path, String after})? todos;

  const _Plan(
    this.change,
    this.edit, {
    this.creates = false,
    this.separator = '',
    this.joins = false,
    this.day,
    this.todos,
  });

  AiChange withNotes(List<String> more) => more.isEmpty
      ? change
      : AiChange(
          segment: change.segment,
          title: change.title,
          notePath: change.notePath,
          state: change.state,
          problem: change.problem,
          warnings: change.warnings,
          notes: [...change.notes, ...more],
          diff: change.diff,
          placement: change.placement,
          noteOptions: change.noteOptions,
          sectionOptions: change.sectionOptions,
        );
}

String _lf(String text) => text.replaceAll('\r\n', '\n');

String _newlineOf(String content) => content.contains('\r\n') ? '\r\n' : '\n';

final RegExp _leadingBlank = RegExp(r'^(?:[^\S\n]*\n)+');
final RegExp _lead = RegExp(r'^\s*(?:[-*+]\s+)?');
final RegExp _doneTodo = RegExp(r'^\[[xX]\](?:\s|$)');

class _Planner {
  final AiVaultData data;
  _Planner(this.data);

  /// 同一份資料只解析一次；勾選、打字時畫面會一直重新檢查
  factory _Planner.of(AiVaultData data) => _cache[data] ??= _Planner(data);
  static final _cache = Expando<_Planner>();

  VaultSchema get _schema => data.schema;

  late final Set<String> existingPaths = {
    for (final n in data.notes) n.filePath,
  };

  late final RegExp _dayHeader = itemHeaderPattern(_schema.dayItem);

  /// 筆記裡所有的訂房代碼與委託人
  late final Set<String> _known = {
    for (final n in data.notes) ...hiddenValues(data.contentOf(n) ?? ''),
  };

  /// 給人看的文字：筆記裡原有的代碼與委託人遮住
  String _show(String text) => maskForDisplay(text, known: _known);

  /// 有日期的單日
  late final List<({DateTime date, ItineraryNote note, DayBlock block})> _days =
      [
        for (final note in data.notes.whereType<ItineraryNote>())
          if (data.contentOf(note) case final content?)
            for (final block in findDayBlocks(content, _schema))
              if (dayDateOf(block.data, _schema.dayItem) case final date?)
                (date: date, note: note, block: block),
      ];

  late final List<WishlistTrip> _wishes = data.wishlistFolder == null
      ? const []
      : collectWishlist(
          notes: data.notes,
          schema: _schema,
          index: data.index,
          folder: data.wishlistFolder!,
        );

  ParsedNote? noteAt(String path) =>
      data.notes.where((n) => n.filePath == path).firstOrNull;

  String? contentAt(String path) {
    final note = noteAt(path);
    return note == null ? null : data.contentOf(note);
  }

  /// 改完的內容要還是同一種筆記，否則行程或景點會整份不見
  /// 這一段改完，整份筆記還認得才算可以套用
  _Plan _checked(_Plan plan) {
    final change = plan.change;
    if (change.state != AiChangeState.ready || plan.creates) return plan;
    final path = change.notePath!;
    if (!keepsKind(path, plan.edit(contentAt(path)!))) {
      throw const _Blocked('套用後 app 會認不得這份筆記，請檢查有沒有多出單日或區塊的標題');
    }
    return plan;
  }

  bool keepsKind(String path, String content) =>
      SchemaParser(
        _schema,
      ).parse(filePath: path, content: content).runtimeType ==
      noteAt(path).runtimeType;

  _Plan plan(AiReplySegment segment, AiPlacement? placement) {
    try {
      if (segment.problem case final problem?) throw _Blocked(problem);
      return _checked(switch (segment.target!) {
        final AiDayTarget t =>
          segment.isNew ? _newDay(segment, t, placement) : _day(segment, t),
        final AiSectionTarget t => _section(segment, t),
        final AiPlaceTarget t =>
          segment.isNew ? _newPlace(segment, t, placement) : _place(segment, t),
        final AiWishTarget t =>
          segment.isNew ? _newWish(segment, t) : _wish(segment, t),
      });
    } on _Blocked catch (e) {
      return _Plan(
        AiChange(
          segment: segment,
          title: _titleOf(segment),
          state: AiChangeState.blocked,
          problem: e.message,
          diff: [
            for (final line in segment.body.split('\n'))
              AiDiffLine(AiDiffKind.same, _show(line)),
          ],
        ),
        (content) => content,
      );
    }
  }

  String _titleOf(AiReplySegment segment) => switch (segment.target) {
    AiDayTarget(:final date) => aiDayTitle(date),
    AiSectionTarget(:final heading) => heading,
    AiPlaceTarget(:final name) => _show(name),
    AiWishTarget(:final name) => _show(name),
    null => segment.name,
  };

  /// 把代號換回原值；版本不符時編號可能對不上，有代號就不能用
  ({String text, List<String> warnings}) _restore(
    AiReplySegment segment,
    String original,
  ) {
    final warnings = <String>[];
    final restored = restoreFields(segment.body, original: _lf(original));
    if (segment.version != aiVersion(original)) {
      // 已經套用過的，還原後就是現在的內容，不必擋
      final applied = restored.text?.trim() == _lf(original).trim();
      if (segment.body.contains('〔已隱藏') && !applied) {
        throw const _Blocked('給 AI 之後內容改過，隱藏的資料對不上，請重新提供給 AI');
      }
      warnings.add('給 AI 之後你改過這裡，套用會蓋掉那些修改');
    }
    if (restored.text == null) {
      throw _Blocked(_show(restored.error!));
    }
    if (restored.removed) warnings.add('有訂房代碼或委託人的那一行被刪掉或改掉了');
    if (restored.reordered) {
      warnings.add('有隱藏資料的項目換了位置或名稱，請確認訂房代碼或委託人沒有跟錯');
    }
    return (text: restored.text!, warnings: warnings);
  }

  /// 新增的內容不會有代號
  String _newBody(AiReplySegment segment) {
    if (segment.body.contains('〔已隱藏')) {
      throw const _Blocked('新增的內容裡有隱藏的資料，沒辦法還原');
    }
    return segment.body;
  }

  /// 比較前後，組出給人看的結果
  AiChange _changeOf(
    AiReplySegment segment, {
    required String path,
    required String before,
    required String after,
    List<String> warnings = const [],
    List<String> notes = const [],
    AiPlacement? placement,
    List<String> noteOptions = const [],
    List<String> sectionOptions = const [],
  }) {
    final same = before == after;
    final active = newActiveContent(before, after);
    if (active.isNotEmpty && segment.body.contains('〔已隱藏')) {
      // 代號那一行沒動，但可以被前後的 HTML 或程式包起來送出去
      throw _Blocked('有隱藏資料的段落不能新增 HTML 或程式碼：${_show(active.first)}');
    }
    return AiChange(
      segment: segment,
      title: _titleOf(segment),
      notePath: path,
      state: same ? AiChangeState.unchanged : AiChangeState.ready,
      warnings: same
          ? const []
          : [
              ...warnings,
              ..._urlWarnings(before, after),
              ..._lost(before, after),
              ..._newCodes(after),
              if (active.isNotEmpty) '有新增的 HTML 或程式碼：${_show(active.first)}',
            ],
      notes: notes,
      diff: [
        for (final d in diffLines(before, after))
          AiDiffLine(d.kind, _show(d.text)),
      ],
      placement: placement,
      noteOptions: noteOptions,
      sectionOptions: sectionOptions,
    );
  }

  /// AI 自己寫的訂房代碼：不是筆記裡原有的，很可能是編的
  List<String> _newCodes(String after) {
    final codes = [
      for (final code in bookingCodesOf(after))
        if (!_known.any((k) => code == k || k.length > 1 && code.contains(k)))
          code,
    ];
    return [if (codes.isNotEmpty) 'AI 新寫的訂房代碼，請確認不是編的：${codes.join('、')}'];
  }

  List<String> _urlWarnings(String before, String after) {
    final urls = newUrls(before, after);
    return [
      if (urls.isNotEmpty) '有新增或改過的網址，會連到：${urls.map((u) => u.host).join('、')}',
    ];
  }

  /// 不見了的花費與已完成項目；只是搬位置或改縮排不算
  List<String> _lost(String before, String after) {
    final expense = RegExp(
      '^${RegExp.escape(_schema.dayItem.expenses.keyword)}\\s*[:：]',
    );
    String bare(String line) => line.replaceFirst(_lead, '').trim();
    final left = [for (final l in after.split('\n')) bare(l)];
    final lost = [
      for (final line in before.split('\n').map(bare))
        if ((expense.hasMatch(line) || _doneTodo.hasMatch(line)) &&
            !left.remove(line))
          line,
    ];
    return [
      if (lost.isNotEmpty) '會刪掉或改掉花費、已完成的項目：${lost.map(_show).join('、')}',
    ];
  }

  /// 去掉標題行（可以沒寫），其餘不能再有會切斷區塊的標題
  String _withoutHeader(
    String text, {
    required bool Function(String line) isHeader,
    required bool Function(String line) isExpected,
    required bool Function(String line) breaks,
  }) {
    final lines = text.split('\n');
    final first = lines.indexWhere((l) => l.trim().isNotEmpty);
    if (first != -1 && isHeader(lines[first].trim())) {
      if (!isExpected(lines[first].trim())) {
        throw _Blocked('標題和段落名稱對不上：${lines[first].trim()}');
      }
      lines.removeRange(0, first + 1);
    }
    for (final line in lines) {
      if (breaks(line.trim())) {
        throw _Blocked('內容裡夾帶了別的標題：${line.trim()}');
      }
    }
    return lines.join('\n').trimRight();
  }

  /// 標題後面的空行沿用原本的，AI 多一行少一行不算修改
  String _keepGap(String body, String original) {
    final text = body.replaceFirst(_leadingBlank, '');
    return text.isEmpty
        ? ''
        : '${_leadingBlank.stringMatch(original) ?? ''}$text';
  }

  // ---- 單日 ----

  DateTime? _headerDate(String line) {
    final heading = _schema.itinerary.sections
        .where((s) => s.hasItems)
        .firstOrNull
        ?.heading;
    final block = findDayBlocks('## $heading\n$line', _schema).firstOrNull;
    return block == null ? null : dayDateOf(block.data, _schema.dayItem);
  }

  String _dayText(String text, DateTime date) => _withoutHeader(
    text,
    isHeader: _dayHeader.hasMatch,
    isExpected: (line) => _headerDate(line) == date,
    breaks: (line) => _dayHeader.hasMatch(line) || h2Pattern.hasMatch(line),
  );

  String _headerOf(String raw) => _lf(raw).split('\n').first;

  _Plan _day(AiReplySegment segment, AiDayTarget target) {
    final found = _days.where((d) => d.date == target.date).toList();
    if (found.isEmpty) {
      throw const _Blocked('還沒有這天。要新增的話，請 AI 把版本碼寫成 new');
    }
    final exact = [
      for (final d in found)
        if (aiVersion(d.block.raw) == segment.version) d,
    ];
    if (found.length > 1 && exact.length != 1) {
      throw const _Blocked('這天寫在好幾份筆記，分不出要改哪一份，請重新提供給 AI');
    }
    final day = exact.firstOrNull ?? found.single;
    final restored = _restore(segment, day.block.raw);
    final before = dayBodyOf(day.block);
    final after = _keepGap(_dayText(restored.text, target.date), before);
    final content = data.contentOf(day.note)!;
    final ref = DayRef(
      section: day.block.section,
      raw: day.block.raw,
      occurrence: findDayBlocks(content, _schema)
          .takeWhile((b) => b.start != day.block.start)
          .where(
            (b) => b.section == day.block.section && b.raw == day.block.raw,
          )
          .length,
    );
    final header = _headerOf(day.block.raw);
    return _Plan(
      _changeOf(
        segment,
        path: day.note.filePath,
        before: '$header\n$before'.trimRight(),
        after: '$header\n$after'.trimRight(),
        warnings: restored.warnings,
      ),
      (content) => updateDayBody(
        content: content,
        schema: _schema,
        ref: ref,
        body: after,
      ),
      day: (note: day.note, date: target.date, before: before, after: after),
    );
  }

  /// 日期最接近 [date] 的行程筆記
  ItineraryNote? _nearest(DateTime date) =>
      nearestItinerary(data.notes.whereType<ItineraryNote>(), _schema, date);

  String _addDay(String content, DateTime date, String body) {
    final String added;
    try {
      added = insertDay(content: content, schema: _schema, date: date);
    } on DayExistsException {
      throw const _Blocked('這天已經有了');
    } on DayHeaderUnsupportedException catch (e) {
      throw _Blocked('$e');
    } on DaySectionNotFoundException catch (e) {
      throw _Blocked('$e');
    }
    final ref = dayRefForDate(content: added, schema: _schema, date: date);
    if (ref == null) throw const _Blocked('沒辦法新增這天');
    return updateDayBody(
      content: added,
      schema: _schema,
      ref: ref,
      body: '\n$body',
    );
  }

  _Plan _newDay(
    AiReplySegment segment,
    AiDayTarget target,
    AiPlacement? placement,
  ) {
    final date = target.date;
    final body = _dayText(
      _newBody(segment),
      date,
    ).replaceFirst(_leadingBlank, '');
    for (final d in _days.where((d) => d.date == date)) {
      if (dayBodyOf(d.block).trim() == body.trim()) {
        return _Plan(
          _changeOf(segment, path: d.note.filePath, before: body, after: body),
          (content) => content,
        );
      }
      throw const _Blocked('這天已經有了，請 AI 改用原本的段落重寫');
    }

    final nearest = _nearest(date);
    final options = [
      for (final n in data.notes.whereType<ItineraryNote>()) n.filePath,
    ]..sort();
    final stem =
        placement?.newFileStem ??
        (placement?.notePath == null &&
                newDayGetsOwnFile(data.notes.whereType<ItineraryNote>())
            ? itineraryStem(date)
            : null);

    final fresh = _addDay(newItineraryContent(_schema), date, body);
    final shown = findDayBlocks(fresh, _schema).single.raw;

    if (stem != null) {
      final path = pathIn(
        folderForItinerary(_schema, nearest),
        '${safeFileStem(stem)}.md',
      );
      return _Plan(
        _changeOf(
          segment,
          path: path,
          before: '',
          after: shown,
          placement: AiPlacement(newFileStem: stem),
          noteOptions: options,
        ),
        (_) => fresh.endsWith('\n') ? fresh : '$fresh\n',
        creates: true,
        separator: ' ',
      );
    }

    final path = placement?.notePath ?? nearest!.filePath;
    final content = contentAt(path);
    if (content == null) throw const _Blocked('找不到要放進去的筆記');
    // 先試一次，不行就在這裡說明原因
    _addDay(content, date, body);
    return _Plan(
      _changeOf(
        segment,
        path: path,
        before: '',
        after: shown,
        placement: AiPlacement(notePath: path),
        noteOptions: options,
      ),
      (content) => _addDay(content, date, body),
    );
  }

  // ---- 文字區塊 ----

  _Plan _section(AiReplySegment segment, AiSectionTarget target) {
    if (segment.isNew) throw const _Blocked('區塊要先在 app 或 Obsidian 建立');
    final note = noteAt('${target.note}.md');
    final found = note == null
        ? const <TextSection>[]
        : [
            for (final s in data.sharableSectionsOf(note))
              if (s.heading == target.heading) s,
          ];
    if (found.isEmpty) throw const _Blocked('找不到這個區塊，或這份筆記不能給 AI 改');
    if (found.length > 1) throw const _Blocked('同名的區塊有兩個以上，分不出要改哪一個');
    final section = found.single;
    final restored = _restore(segment, section.raw);
    final before = sectionBodyOf(section);
    final after = _keepGap(
      _withoutHeader(
        restored.text,
        isHeader: h2Pattern.hasMatch,
        isExpected: (line) =>
            h2Pattern.firstMatch(line)!.group(1)!.trim() == target.heading,
        breaks: h2Pattern.hasMatch,
      ),
      before,
    );
    final ref = SectionRef(
      heading: section.heading,
      raw: section.raw,
      note: note is LocationNote
          ? SchemaNoteKind.placeList
          : SchemaNoteKind.itinerary,
    );
    final header = _headerOf(section.raw);
    return _Plan(
      _changeOf(
        segment,
        path: note!.filePath,
        before: '$header\n$before'.trimRight(),
        after: '$header\n$after'.trimRight(),
        warnings: restored.warnings,
      ),
      (content) => updateSectionBody(
        content: content,
        schema: _schema,
        ref: ref,
        body: after,
      ),
      todos: section.heading == _schema.itinerary.todoHeading
          ? (path: note.filePath, after: after)
          : null,
    );
  }

  // ---- 景點 ----

  /// 座標與地圖 ID 的 key：AI 很容易編出來，一律不收
  late final Set<String> _locationKeys = {
    ...?_schema.placeItem.roles[ItemRole.coordinates],
    ...?_schema.placeItem.roles[ItemRole.placeId],
  };

  String? get _nameKey => _schema.placeItem.roles[ItemRole.name]?.firstOrNull;

  /// 檢查一段景點的標題與結構，回傳各欄位的值
  Map<String, String> _placeValues(String text, String name) {
    final header = itemHeaderPattern(_schema.placeItem);
    final lines = text.split('\n');
    if (!header.hasMatch(lines.first.trim())) {
      throw const _Blocked('少了景點的標題行');
    }
    for (final line in lines.skip(1).map((l) => l.trim())) {
      if (header.hasMatch(line) || h2Pattern.hasMatch(line)) {
        throw _Blocked('內容裡夾帶了別的標題：$line');
      }
    }
    final values = editablePlaceValues(_schema.placeItem, text);
    if (values[_nameKey]?.trim() != name.trim()) {
      throw const _Blocked('景點名稱不能由 AI 改（會弄斷筆記裡的連結），請在 app 裡改');
    }
    return values;
  }

  bool _hasLocation(Map<String, String> values) =>
      _locationKeys.any((k) => (values[k] ?? '').trim().isNotEmpty);

  /// [text] 裡沒辦法寫進 [result] 的行；座標與地圖 ID 另外說明，不算
  List<String> _dropped(String text, String result) {
    final kept = {for (final l in result.split('\n')) l.trim()};
    final location = [
      for (final f in _schema.placeItem.fields)
        if (f.keys.any(_locationKeys.contains)) '- ${f.label}：',
    ];
    return [
      for (final line in text.split('\n').map((l) => l.trim()))
        if (line.isNotEmpty &&
            !kept.contains(line) &&
            !location.any(line.startsWith))
          line,
    ];
  }

  List<String> _droppedWarning(List<String> dropped) => [
    if (dropped.isNotEmpty) '這幾行放不進景點的欄位，不會寫入：${dropped.map(_show).join('、')}',
  ];

  _Plan _place(AiReplySegment segment, AiPlaceTarget target) {
    final note = noteAt('${target.list}.md');
    final content = note is LocationNote ? data.contentOf(note) : null;
    final found = [
      if (content != null)
        for (final b in findPlaceBlocks(content, _schema))
          if ('${b.data[_nameKey] ?? ''}'.trim() == target.name.trim()) b,
    ];
    if (found.isEmpty) {
      throw const _Blocked('找不到這個景點。要新增的話，請 AI 把版本碼寫成 new');
    }
    if (found.length > 1) throw const _Blocked('同名的景點有兩個以上，分不出要改哪一個');
    final block = found.single;
    final raw = _lf(block.raw);
    final restored = _restore(segment, block.raw);
    final values = _placeValues(restored.text, target.name);
    final current = editablePlaceValues(_schema.placeItem, raw);
    final changes = {
      for (final MapEntry(:key, :value) in values.entries)
        if (!_locationKeys.contains(key) &&
            value.trim() != current[key]?.trim())
          key: value,
    };
    final moved = _locationKeys.any(
      (k) => (values[k] ?? '').trim() != (current[k] ?? '').trim(),
    );
    final ref = PlaceRef(section: block.section, raw: block.raw, occurrence: 0);
    String edit(String content) => updatePlace(
      content: content,
      schema: _schema,
      ref: ref,
      changes: changes,
    );
    final String result;
    try {
      result = _lf(
        findPlaceBlocks(edit(content!), _schema)
            .singleWhere(
              (b) => '${b.data[_nameKey] ?? ''}'.trim() == target.name.trim(),
            )
            .raw,
      );
    } on PlaceInsertException catch (e) {
      throw _Blocked('$e');
    }
    final dropped = _dropped(restored.text, result);
    if (changes.isEmpty && dropped.isNotEmpty) {
      throw _Blocked(_droppedWarning(dropped).single);
    }
    return _Plan(
      _changeOf(
        segment,
        path: note!.filePath,
        before: raw,
        after: result,
        warnings: [...restored.warnings, ..._droppedWarning(dropped)],
        notes: [if (moved) '座標與地圖 ID 沿用原本的，不採用 AI 給的'],
      ),
      edit,
    );
  }

  _Plan _newPlace(
    AiReplySegment segment,
    AiPlaceTarget target,
    AiPlacement? placement,
  ) {
    final lists = data.notes.whereType<LocationNote>().toList();
    final listName = p.posix.basename(target.list);
    // 名稱完全一樣的優先；AI 少寫資料夾時，檔名只對得上一份就是它
    final sameName = lists.where(
      (n) => p.posix.basename(aiNoteName(n.filePath)) == listName,
    );
    final chosen = placement?.notePath;
    final note = chosen != null
        ? lists.where((n) => n.filePath == chosen).firstOrNull
        : lists
                  .where((n) => aiNoteName(n.filePath) == target.list)
                  .firstOrNull ??
              (sameName.length == 1 ? sameName.single : null);
    if (note == null && (chosen != null || sameName.length > 1)) {
      throw const _Blocked('找不到這份景點清單');
    }
    if (note == null) return _newPlaceInNewList(segment, target, placement);
    final content = data.contentOf(note);
    if (content == null) throw const _Blocked('找不到這份景點清單');
    // 清單本來不存在、改放進既有的：還可以改回建立新的
    final moved = chosen != null;
    final text = _newBody(segment);
    final given = _placeValues(text, target.name);
    final values = {
      for (final MapEntry(:key, :value) in given.entries)
        key: _locationKeys.contains(key) ? '' : value,
    };
    for (final b in findPlaceBlocks(content, _schema)) {
      if ('${b.data[_nameKey] ?? ''}'.trim() != target.name.trim()) continue;
      final current = editablePlaceValues(_schema.placeItem, _lf(b.raw))
        ..updateAll((k, v) => _locationKeys.contains(k) ? '' : v.trim());
      if (mapEquals(current, {
        for (final e in values.entries) e.key: e.value.trim(),
      })) {
        return _Plan(
          _changeOf(segment, path: note.filePath, before: text, after: text),
          (content) => content,
        );
      }
      throw const _Blocked('已經有同名的景點，請 AI 改用原本的段落重寫');
    }

    final headings = {
      for (final line in _lf(content).split('\n'))
        ?h2Pattern.firstMatch(line.trim())?.group(1)?.trim(),
    };
    final options = [
      for (final s in _schema.placeList.sections)
        if (s.hasItems && headings.contains(s.heading)) s.heading,
    ];
    if (options.isEmpty) throw const _Blocked('這份景點清單沒有可以放景點的區塊');
    final section = placement?.placeSection ?? options.first;
    String edit(String content) => insertPlaceItem(
      content: content,
      schema: _schema,
      sectionHeading: section,
      values: values,
    );
    final String result;
    try {
      result = _lf(
        findPlaceBlocks(edit(content), _schema)
            .singleWhere(
              (b) => '${b.data[_nameKey] ?? ''}'.trim() == target.name.trim(),
            )
            .raw,
      );
    } on PlaceInsertException catch (e) {
      throw _Blocked('$e');
    }
    return _Plan(
      _changeOf(
        segment,
        path: note.filePath,
        before: '',
        after: result,
        warnings: _droppedWarning(_dropped(text, result)),
        notes: [if (_hasLocation(given)) _locationLater],
        placement: AiPlacement(placeSection: section, notePath: chosen),
        noteOptions: moved ? _listPaths : const [],
        sectionOptions: options,
      ),
      edit,
    );
  }

  static const String _locationLater = '座標與地圖 ID 先留空，之後用「沒座標」逐個補';

  List<String> get _listPaths =>
      [for (final n in data.notes.whereType<LocationNote>()) n.filePath]
        ..sort();

  /// 清單還不存在：連清單一起建立。AI 也可能只是寫錯名稱，所以加警告（預設不勾），
  /// 並可以改放進既有的清單
  _Plan _newPlaceInNewList(
    AiReplySegment segment,
    AiPlaceTarget target,
    AiPlacement? placement,
  ) {
    final title = safeFileStem(p.posix.basename(target.list));
    final text = _newBody(segment);
    final given = _placeValues(text, target.name);
    final values = {
      for (final MapEntry(:key, :value) in given.entries)
        key: _locationKeys.contains(key) ? '' : value,
    };
    final options = [
      for (final s in _schema.placeList.sections)
        if (s.hasItems) s.heading,
    ];
    final section = placement?.placeSection ?? options.first;
    String edit(String content) {
      final base = content.isEmpty
          ? newPlaceListContent(title, _schema)
          : content;
      final exists = findPlaceBlocks(
        base,
        _schema,
      ).any((b) => '${b.data[_nameKey] ?? ''}'.trim() == target.name.trim());
      if (exists) throw StateError('「${target.name}」重複了，請只留一段');
      return insertPlaceItem(
        content: base,
        schema: _schema,
        sectionHeading: section,
        values: values,
      );
    }

    final String result;
    try {
      result = findPlaceBlocks(edit(''), _schema).single.raw;
    } on PlaceInsertException catch (e) {
      throw _Blocked('$e');
    }
    final folder = folderForPlaceList(
      _schema,
      _listPaths,
      defaultDirectoryExists: existingPaths.any(
        (path) => path.startsWith('$placeListDirectory/'),
      ),
    );
    return _Plan(
      _changeOf(
        segment,
        path: pathIn(folder, '$title.md'),
        before: '',
        after: result,
        warnings: [
          '還沒有「$title」這份景點清單，會建立新的',
          ..._droppedWarning(_dropped(text, result)),
        ],
        notes: [if (_hasLocation(given)) _locationLater],
        placement: AiPlacement(placeSection: section, newFileStem: title),
        noteOptions: _listPaths,
        sectionOptions: options,
      ),
      edit,
      creates: true,
      separator: ' ',
      joins: true,
    );
  }

  // ---- 待選行程 ----

  void _checkWish(String text) {
    final parsed = SchemaParser(_schema).parse(filePath: 'x.md', content: text);
    if (parsed is! GenericNote) {
      throw const _Blocked('內容有單日或景點的標題，會變成行程或景點清單');
    }
  }

  _Plan _wish(AiReplySegment segment, AiWishTarget target) {
    final found = _wishes.where((w) => w.title == target.name).toList();
    if (found.isEmpty) {
      throw const _Blocked('找不到這個待選行程。要新增的話，請 AI 把版本碼寫成 new');
    }
    if (found.length > 1) throw const _Blocked('同名的待選行程有兩個以上，分不出要改哪一個');
    final note = found.single.note;
    final original = data.contentOf(note)!;
    final raw = original.trimRight();
    final restored = _restore(segment, raw);
    final before = _lf(raw);
    final after = _keepGap(restored.text.trimRight(), before);
    if (after.isEmpty) throw const _Blocked('內容是空的；要刪除請在 app 或 Obsidian 刪檔案');
    _checkWish(after);
    return _Plan(
      _changeOf(
        segment,
        path: note.filePath,
        before: before,
        after: after,
        warnings: restored.warnings,
      ),
      (content) =>
          after.replaceAll('\n', _newlineOf(content)) +
          content.substring(content.trimRight().length),
    );
  }

  _Plan _newWish(AiReplySegment segment, AiWishTarget target) {
    final body = _newBody(segment).trim();
    if (body.isEmpty) throw const _Blocked('內容是空的');
    _checkWish(body);
    // 建立時檔名可能換掉不能用的字、同名加數字，所以用檔名找
    final stem = safeFileStem(target.name);
    final sameName = RegExp('^${RegExp.escape(stem)}\\d*\$');
    for (final w in _wishes.where((w) => sameName.hasMatch(w.title))) {
      if (_lf(w.note.rawContent).trim() == body) {
        return _Plan(
          _changeOf(segment, path: w.note.filePath, before: body, after: body),
          (content) => content,
        );
      }
    }
    final folder = data.wishlistFolder ?? defaultWishlistFolder;
    final path = availablePath('$folder/$stem.md', existingPaths);
    return _Plan(
      _changeOf(segment, path: path, before: '', after: body),
      (_) => '$body\n',
      creates: true,
    );
  }

  // ---- 出門提醒 ----

  /// [plan] 改了單日之後，還停在舊時間的出門提醒
  List<String> staleDepartures(_Plan plan, List<_Plan> chosen) {
    final day = plan.day;
    final heading = _schema.itinerary.todoHeading;
    if (day == null ||
        heading == null ||
        plan.change.state != AiChangeState.ready) {
      return const [];
    }
    final before = DayBody.parse(day.before), after = DayBody.parse(day.after);
    final kept = {
      for (var i = 0; i < after.blocks.length; i++)
        if (after.blocks[i].isItem)
          (draftFromItem(after, i).bodyText, after.blocks[i].time?.start),
    };
    final result = <String>[];
    for (final note in data.notes.whereType<ItineraryNote>()) {
      final section = data
          .sectionsOf(note)
          .where((s) => s.heading == heading)
          .firstOrNull;
      if (section == null) continue;
      final now = DayBody.parse(sectionBodyOf(section));
      final edited = chosen
          .where((c) => c.todos?.path == note.filePath)
          .firstOrNull
          ?.todos
          ?.after;
      final lines = {
        for (final t in todosOf(edited == null ? now : DayBody.parse(edited)))
          t.line.trim(),
      };
      for (var i = 0; i < before.blocks.length; i++) {
        if (!before.blocks[i].isItem) continue;
        final title = draftFromItem(before, i).bodyText;
        if (kept.contains((title, before.blocks[i].time?.start))) continue;
        final todo = findDeparture(now, title: title, date: day.date).match;
        if (todo == null || !lines.contains(todo.line.trim())) continue;
        final at = todo.reminder!;
        result.add(
          '「${_show(todo.text)}」的提醒還是 ${at.month}/${at.day} '
          '${at.hour.toString().padLeft(2, '0')}:'
          '${at.minute.toString().padLeft(2, '0')}',
        );
      }
    }
    return result;
  }
}

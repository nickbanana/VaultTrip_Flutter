/// 全域搜尋：把所有已解析的筆記攤平成可搜尋的條目，再用關鍵字比對（純 Dart）。
///
/// 筆記量是幾十到幾百份，每次輸入直接掃描就夠快，不需要倒排索引。
library;

import 'package:flutter/foundation.dart';

import '../../models/item_views.dart';
import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/schema_parser.dart';
import '../schema/todo_list.dart';
import 'search_text.dart';

/// 結果的分組種類（依顯示順序）
enum SearchKind {
  itinerary('行程'),
  place('景點'),
  todo('待辦'),
  note('一般筆記');

  final String label;
  const SearchKind(this.label);
}

/// 點結果後要開的頁面
@immutable
sealed class SearchTarget {
  const SearchTarget();
}

/// 開整份筆記（行程頁、景點清單頁或筆記檢視，依筆記種類分流）
class NoteTarget extends SearchTarget {
  const NoteTarget();
}

/// 開單日頁：[section] 是區塊標題，[index] 是它在區塊單日項目裡的序號
class DayTarget extends SearchTarget {
  final String section;
  final int index;
  const DayTarget(this.section, this.index);
}

/// 開景點詳情：[section] 是區塊標題，[index] 是它在區塊裡的序號
class PlaceTarget extends SearchTarget {
  final String section;
  final int index;
  const PlaceTarget(this.section, this.index);
}

/// 一筆可搜尋的條目（一份筆記、一天、一個景點、一筆待辦或一個文字區塊）
@immutable
class SearchEntry {
  final SearchKind kind;

  /// 所在筆記
  final String filePath;
  final String noteTitle;

  /// 結果的標題（日標題、景點名稱、待辦內容、區塊標題、筆記標題）
  final String title;

  /// 輔助說明（所在區塊、日期等）；沒有為 null
  final String? context;

  /// 內文各行（已去掉連結語法）；結果會顯示命中的那一行
  final List<String> lines;

  final SearchTarget target;

  /// 標題、各行與檔名接起來、正規化後的文字；比對用
  final String haystack;

  const SearchEntry({
    required this.kind,
    required this.filePath,
    required this.noteTitle,
    required this.title,
    this.context,
    this.lines = const [],
    required this.target,
    required this.haystack,
  });

  factory SearchEntry.of({
    required SearchKind kind,
    required ParsedNote note,
    required String title,
    String? context,
    String body = '',
    required SearchTarget target,
    bool includeFileName = false,
  }) {
    final plainTitle = searchableText(title);
    final lines = [
      for (final line in body.split('\n'))
        if (searchableText(line).trim().isNotEmpty) searchableText(line).trim(),
    ];
    return SearchEntry(
      kind: kind,
      filePath: note.filePath,
      noteTitle: note.title,
      title: plainTitle,
      context: context,
      lines: lines,
      target: target,
      haystack: normalizeSearchText(
        [
          plainTitle,
          ?context,
          ...lines,
          if (includeFileName) _baseName(note.filePath),
        ].join('\n'),
      ),
    );
  }
}

String _baseName(String path) {
  final name = path.substring(path.lastIndexOf('/') + 1);
  return name.endsWith('.md') ? name.substring(0, name.length - 3) : name;
}

/// 一筆命中：命中的那一行（沒有就是標題命中）與命中字的範圍
@immutable
class SearchHit {
  final SearchEntry entry;

  /// 命中的內文行；只有標題命中時為 null
  final String? line;

  /// [line]（或沒有 [line] 時的標題）裡的命中範圍；位置對不回原文時為空
  final List<({int start, int end})> ranges;

  const SearchHit(this.entry, this.line, this.ranges);
}

/// 依 [schema] 把 [notes] 攤平成條目。傳給 `compute` 用，所以是頂層函式。
List<SearchEntry> buildSearchIndex(
  ({List<ParsedNote> notes, VaultSchema schema}) args,
) {
  final schema = args.schema;
  final entries = <SearchEntry>[];
  for (final note in args.notes) {
    switch (note) {
      case ItineraryNote():
        _itineraryEntries(note, schema, entries);
      case LocationNote():
        _locationEntries(note, schema, entries);
      case GenericNote():
        entries.add(
          SearchEntry.of(
            kind: SearchKind.note,
            note: note,
            title: note.title,
            body: note.rawContent,
            target: const NoteTarget(),
            includeFileName: true,
          ),
        );
    }
  }
  return entries;
}

void _itineraryEntries(
  ItineraryNote note,
  VaultSchema schema,
  List<SearchEntry> out,
) {
  out.add(
    SearchEntry.of(
      kind: SearchKind.itinerary,
      note: note,
      title: note.title,
      target: const NoteTarget(),
      includeFileName: true,
    ),
  );
  final todoHeading = schema.itinerary.todoHeading;
  for (final MapEntry(key: section, value: value) in note.data.entries) {
    if (value is List) {
      for (var i = 0; i < value.length; i++) {
        final data = value[i] as Map<String, dynamic>;
        final view = DayItemView(schema.dayItem, data);
        out.add(
          SearchEntry.of(
            kind: SearchKind.itinerary,
            note: note,
            title: view.title.replaceFirst(RegExp(r'^#+\s*'), ''),
            context: '${note.title} · $section',
            body: view.content ?? '',
            target: DayTarget(section, i),
          ),
        );
      }
    } else if (value is String && value.trim().isNotEmpty) {
      if (section == todoHeading) {
        for (final todo in todosOfSection(value)) {
          out.add(
            SearchEntry.of(
              kind: SearchKind.todo,
              note: note,
              title: todo.text,
              context: note.title,
              target: const NoteTarget(),
            ),
          );
        }
      } else {
        out.add(
          SearchEntry.of(
            kind: SearchKind.itinerary,
            note: note,
            title: section,
            context: note.title,
            body: value,
            target: const NoteTarget(),
          ),
        );
      }
    }
  }
}

void _locationEntries(
  LocationNote note,
  VaultSchema schema,
  List<SearchEntry> out,
) {
  out.add(
    SearchEntry.of(
      kind: SearchKind.place,
      note: note,
      title: note.title,
      target: const NoteTarget(),
      includeFileName: true,
    ),
  );
  for (final MapEntry(key: section, value: value) in note.data.entries) {
    if (value is List) {
      for (var i = 0; i < value.length; i++) {
        final data = value[i] as Map<String, dynamic>;
        final view = PlaceItemView(schema.placeItem, data);
        // 景點的所有欄位值（網址、地圖 ID、已預約的 x 不比對，免得雜訊太多）
        final skipKeys = {
          ...?schema.placeItem.roles[ItemRole.mapsUrl],
          ...?schema.placeItem.roles[ItemRole.placeId],
          ...?schema.placeItem.roles[ItemRole.reserved],
          ...?schema.placeItem.roles[ItemRole.coordinates],
        };
        final name = view.name ?? '無名稱';
        final body = [
          for (final e in data.entries)
            if (!skipKeys.contains(e.key) &&
                e.key != schema.placeItem.roles[ItemRole.name]?.first)
              if ('${e.value}'.trim().isNotEmpty)
                e.key == SchemaParser.itemContentKey
                    ? '${e.value}'
                    : '${e.key}：${e.value}',
        ].join('\n');
        out.add(
          SearchEntry.of(
            kind: SearchKind.place,
            note: note,
            title: name,
            context: '${note.title} · $section',
            body: body,
            target: PlaceTarget(section, i),
          ),
        );
      }
    } else if (value is String && value.trim().isNotEmpty) {
      out.add(
        SearchEntry.of(
          kind: SearchKind.place,
          note: note,
          title: section,
          context: note.title,
          body: value,
          target: const NoteTarget(),
        ),
      );
    }
  }
}

/// 在 [index] 裡搜尋 [query]：關鍵字以空白分隔，全部都要命中（AND）；
/// 沒有關鍵字回傳空清單。結果依 [SearchKind] 的順序，同種類維持筆記與原文順序。
List<SearchHit> searchEntries(List<SearchEntry> index, String query) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return const [];
  final hits = <SearchHit>[];
  for (final entry in index) {
    if (terms.every(entry.haystack.contains)) {
      hits.add(_hitOf(entry, terms));
    }
  }
  // List.sort 不穩定，用 index 當第二鍵
  final order = {for (var i = 0; i < hits.length; i++) hits[i]: i};
  hits.sort((a, b) {
    final byKind = a.entry.kind.index.compareTo(b.entry.kind.index);
    return byKind != 0 ? byKind : order[a]!.compareTo(order[b]!);
  });
  return hits;
}

SearchHit _hitOf(SearchEntry entry, List<String> terms) {
  // 標題命中就不顯示內文行；否則取命中最多關鍵字的那一行
  final titleRanges = _rangesIn(entry.title, terms);
  if (titleRanges.isNotEmpty) return SearchHit(entry, null, titleRanges);
  String? best;
  var bestCount = 0;
  for (final line in entry.lines) {
    final normalized = normalizeSearchText(line);
    final count = terms.where(normalized.contains).length;
    if (count > bestCount) {
      best = line;
      bestCount = count;
    }
  }
  if (best == null) return SearchHit(entry, null, const []);
  return SearchHit(entry, best, _rangesIn(best, terms));
}

/// [text] 裡各關鍵字的命中範圍（已排序、合併重疊）。正規化後長度改變
/// （半形濁音合併）時對不回原文，回傳空清單。
List<({int start, int end})> _rangesIn(String text, List<String> terms) {
  final normalized = normalizeSearchText(text);
  if (normalized.length != text.length) return const [];
  final found = <({int start, int end})>[];
  for (final term in terms) {
    var from = 0;
    while (true) {
      final at = normalized.indexOf(term, from);
      if (at == -1) break;
      found.add((start: at, end: at + term.length));
      from = at + term.length;
    }
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  final merged = <({int start, int end})>[];
  for (final r in found) {
    if (merged.isNotEmpty && r.start <= merged.last.end) {
      final last = merged.removeLast();
      merged.add((start: last.start, end: r.end > last.end ? r.end : last.end));
    } else {
      merged.add(r);
    }
  }
  return merged;
}

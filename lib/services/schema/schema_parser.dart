import 'package:path/path.dart' as p;

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';

/// 依 [VaultSchema] 解析筆記文字（純 Dart，不讀檔案）。
///
/// 輸出維持原本的 `Map<String, dynamic>` 形狀：
/// - 有項目的區塊（H2）→ `List<Map>`，每個項目的 key 是標題行與欄位行裡的 key；
///   項目標題底下沒有對應欄位的文字放在 [itemContentKey]
/// - 其他區塊 → 區塊內的文字
class SchemaParser {
  /// 項目標題底下沒有對應欄位的文字，解析後存放的 key
  static const String itemContentKey = '內容';

  final VaultSchema schema;

  late final _Item _dayItem = _Item.compile(schema.dayItem, identityKey: null);
  late final _Item _placeItem = _Item.compile(
    schema.placeItem,
    identityKey: schema.placeItem.roles[ItemRole.placeId]?.firstOrNull,
  );
  late final RegExp? _placeListFingerprint = _headingFingerprint(
    schema.placeList,
  );

  SchemaParser(this.schema);

  /// 解析一份筆記的內容。[filePath] 只用來取標題與記錄來源。
  ParsedNote parse({required String filePath, required String content}) {
    final title = parseTitle(content, p.basenameWithoutExtension(filePath));

    // 行程：內容裡有單日標題；景點清單：有 H2 以景點清單區塊的 emoji 開頭
    if (_dayItem.header.hasMatch(content)) {
      return ItineraryNote(
        filePath: filePath,
        title: title,
        data: _parseSections(content, schema.itinerary, _dayItem),
      );
    }
    if (_placeListFingerprint?.hasMatch(content) ?? false) {
      return LocationNote(
        filePath: filePath,
        title: title,
        data: _parseSections(content, schema.placeList, _placeItem),
      );
    }
    return GenericNote(filePath: filePath, title: title, rawContent: content);
  }

  static String parseTitle(String content, String fallback) {
    final h1Match = RegExp(r'^#\s+(.*)').firstMatch(content.trim());
    return h1Match?.group(1)?.trim() ?? fallback;
  }

  /// 景點清單的辨識：H2 標題的第一個字元（emoji）集合。
  /// 例如 `^##\s*(🏨|🗺|🛍)`。沒有任何區塊時回傳 null（永遠不符合）。
  static RegExp? _headingFingerprint(NoteSchema note) {
    final fingerprints = <String>{
      for (final section in note.sections)
        if (section.heading.trim().isNotEmpty)
          String.fromCharCode(section.heading.trim().runes.first),
    };
    if (fingerprints.isEmpty) return null;
    final joined = fingerprints.map(RegExp.escape).join('|');
    return RegExp('^##\\s*($joined)', multiLine: true);
  }

  // ---------------------------------------------------------------
  // 區塊與項目的逐行解析
  // ---------------------------------------------------------------
  Map<String, dynamic> _parseSections(
    String content,
    NoteSchema note,
    _Item item,
  ) {
    final hasItemsByHeading = <String, bool>{};
    for (final section in note.sections) {
      hasItemsByHeading.putIfAbsent(section.heading, () => section.hasItems);
    }

    final result = <String, dynamic>{};
    String? currentH2Key;
    var currentIsItems = false;

    // 區塊內的文字（只有「沒有項目」的區塊會用到）
    var blockLines = <String>[];
    // 有項目的區塊：已完成的項目、正在處理的項目
    var items = <Map<String, dynamic>>[];
    Map<String, dynamic>? currentItem;
    var currentItemContentLines = <String>[];

    void commitItem() {
      final data = currentItem;
      if (data == null) return;
      // 只有空白的內容（例如檔案結尾的換行、項目後的空行）視為沒有內容
      final text = currentItemContentLines.join('\n').trim();
      if (text.isNotEmpty) data[itemContentKey] = text;
      items.add(data);
      currentItem = null;
      currentItemContentLines = [];
    }

    void commitSection() {
      commitItem();
      final key = currentH2Key;
      if (key != null) {
        _mergeSection(
          result,
          key,
          currentIsItems ? List<Map<String, dynamic>>.of(items) : blockLines.join('\n').trim(),
          currentIsItems ? item.identityKey : null,
        );
      }
      blockLines = [];
      items = [];
    }

    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        // 正在處理項目時，空行屬於項目的內容
        if (currentItem != null) currentItemContentLines.add(line);
        continue;
      }

      final h2 = _h2.firstMatch(trimmed);
      final itemHeader = currentIsItems ? item.header.firstMatch(trimmed) : null;

      if (h2 != null) {
        commitSection();
        currentH2Key = h2.group(1)!.trim();
        currentIsItems = hasItemsByHeading[currentH2Key] ?? false;
      } else if (itemHeader != null) {
        commitItem();
        currentItem = {
          for (var i = 0; i < item.headerKeys.length; i++)
            item.headerKeys[i]: itemHeader.group(i + 1)?.trim() ?? '',
        };
      } else if (currentItem != null && currentIsItems) {
        // 符合欄位行就取值；否則是項目的自由文字
        final matched = item.fields
            .map((f) => (f, f.regex.firstMatch(trimmed)))
            .where((m) => m.$2 != null)
            .firstOrNull;
        if (matched != null) {
          final (field, match) = matched;
          for (var i = 0; i < field.keys.length; i++) {
            currentItem![field.keys[i]] = match!.group(i + 1)?.trim() ?? '';
          }
        } else {
          currentItemContentLines.add(line);
        }
      } else if (currentH2Key != null) {
        // 區塊內的文字；有項目的區塊裡，第一個項目之前的文字會被丟棄
        blockLines.add(line);
      }
    }
    commitSection();
    return result;
  }

  static final RegExp _h2 = RegExp(r'^##\s+(.*)');

  /// 把一個 H2 區塊的內容放進結果。同名區塊出現多次時合併：
  /// 項目依序接在後面；後面的項目若 [identityKey] 有值且與前面已有的項目相同，
  /// 就併入那個項目（見 [_mergeItem]），不另外新增。文字區塊以換行接起來。
  void _mergeSection(
    Map<String, dynamic> result,
    String key,
    Object value,
    String? identityKey,
  ) {
    final existing = result[key];
    if (existing is List && value is List<Map<String, dynamic>>) {
      final merged = [
        for (final item in existing.cast<Map<String, dynamic>>())
          Map<String, dynamic>.of(item),
      ];
      // 合併前已經有的項目：識別值 → 位置
      final indexById = <String, int>{};
      if (identityKey != null) {
        for (var i = 0; i < merged.length; i++) {
          final id = merged[i][identityKey] as String?;
          if (id != null && id.isNotEmpty) indexById.putIfAbsent(id, () => i);
        }
      }
      final existingCount = merged.length;
      for (final item in value) {
        final id = identityKey == null ? null : item[identityKey] as String?;
        final index = (id != null && id.isNotEmpty) ? indexById[id] : null;
        if (index != null && index < existingCount) {
          _mergeItem(merged[index], item);
        } else {
          merged.add(item);
        }
      }
      result[key] = merged;
    } else if (existing is String && value is String) {
      result[key] = [existing, value].where((t) => t.isNotEmpty).join('\n');
    } else {
      result[key] = value;
    }
  }

  /// 把 [extra] 併入 [base]（同一個地點出現兩次）：
  /// 已有的值優先；[base] 缺少或是空字串的欄位，改用 [extra] 的值；
  /// 自由文字的「內容」若兩邊都有且後者還沒出現過，以空行接起來。
  void _mergeItem(Map<String, dynamic> base, Map<String, dynamic> extra) {
    extra.forEach((key, value) {
      final current = base[key];
      final currentEmpty =
          current == null || (current is String && current.isEmpty);
      if (currentEmpty) {
        base[key] = value;
      } else if (key == itemContentKey &&
          value is String &&
          value.isNotEmpty &&
          !current.toString().split('\n\n').contains(value)) {
        base[key] = '$current\n\n$value';
      }
    });
  }
}

/// 一種項目（單日、景點）編譯後的比對規則
class _Item {
  /// 標題行；`{key}` 的位置依序對應 [headerKeys]
  final RegExp header;
  final List<String> headerKeys;
  final List<_Field> fields;

  /// 同名區塊合併時用來判斷「同一個項目」的 key
  final String? identityKey;

  _Item({
    required this.header,
    required this.headerKeys,
    required this.fields,
    required this.identityKey,
  });

  static final RegExp _headerPlaceholder = RegExp(r'\{([^{}]*)\}');

  factory _Item.compile(ItemSchema item, {required String? identityKey}) {
    final keys = _headerPlaceholder
        .allMatches(item.header)
        .map((m) => m.group(1)!.trim())
        .toList();
    return _Item(
      header: _lineRegex(item.header.split(_headerPlaceholder)),
      headerKeys: keys,
      fields: [for (final f in item.fields) _Field.compile(f)],
      identityKey: identityKey,
    );
  }
}

/// 項目裡的一個欄位行，例如 `- 網址：{網址}`
class _Field {
  final RegExp regex;

  /// 依序對應 [regex] 的各個捕獲組
  final List<String> keys;
  _Field(this.regex, this.keys);

  factory _Field.compile(FieldSchema field) {
    if (field.type == FieldType.checkbox) {
      // `- [x] 標籤`：方框內的字元是資料（x 或空白）
      return _Field(_lineRegex(['- [', '] ${field.label}']), field.keys);
    }
    // `- 標籤：值`；座標是 `- 標籤：緯度, 經度`
    return _Field(
      _lineRegex([
        '- ${field.label}：',
        for (var i = 1; i < field.keys.length; i++) ', ',
        '',
      ]),
      field.keys,
    );
  }
}

/// 靜態文字片段以 `(.*)` 連接，且必須從行首開始符合
RegExp _lineRegex(List<String> staticParts) {
  final buffer = StringBuffer('^');
  for (var i = 0; i < staticParts.length; i++) {
    buffer.write(RegExp.escape(staticParts[i]));
    if (i < staticParts.length - 1) buffer.write('(.*)');
  }
  return RegExp(buffer.toString(), multiLine: true);
}

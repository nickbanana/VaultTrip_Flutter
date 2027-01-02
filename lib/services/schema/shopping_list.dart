import 'package:flutter/foundation.dart';

import '../../models/budget.dart';
import '../../models/vault_schema.dart';
import '../../utils/date_format.dart';
import '../images/image_links.dart';
import '../wikilink/wikilink_resolver.dart';
import 'day_body.dart';
import 'day_patcher.dart';
import 'section_patcher.dart';

/// 要改的代購項目已經不是畫面上那一筆（檔案被改過）
class ShoppingChangedException implements Exception {
  const ShoppingChangedException();

  @override
  String toString() => '這個代購項目已變更：請回行程頁下拉重新整理，或到 Obsidian 修改';
}

/// 這個 schema 沒有代購區塊，或檔案裡找不到它
class ShoppingSectionMissingException implements Exception {
  final String? heading;
  const ShoppingSectionMissingException(this.heading);

  @override
  String toString() =>
      heading == null ? '這個 schema 沒有代購區塊' : '找不到代購區塊「$heading」';
}

/// 代購項目底下的欄位，依寫入時的順序。第一版寫死，不放進 schema。
enum _Field {
  client(['委託', '委託人']),
  quantity(['數量']),
  // 預算、實付是單價（乘以數量才是總額）；舊筆記的「預算」「實付」照樣讀成單價
  budget(['單項預算', '預算']),
  paid(['單項實付', '實付']),
  // 選填：整筆實付的總額（折扣、免稅除不盡時照收據填），有寫就以它為準
  paidSum(['實付總額']),
  place(['地點']),
  date(['日期', '預計購買日']),
  url(['網址', '參考網址']),
  image(['圖片', '參考圖片']),
  received(['已收款', '收款']),
  remark(['備註']);

  /// 讀檔時認得的名稱（小寫）；第一個是寫入時的標準名稱
  final List<String> names;
  const _Field(this.names);

  String get label => names.first;
}

_Field? _fieldOf(String key) {
  final k = key.trim().toLowerCase();
  return _Field.values.where((f) => f.names.contains(k)).firstOrNull;
}

final RegExp _checkbox = RegExp(r'^\[([ xX])\]([ \t]+|$)');
final RegExp _field = RegExp(r'^([^:：\[\]]+)[:：]\s*(.*)$');
final RegExp _wikilink = RegExp(r'\[\[([^\[\]|]*)(?:\|([^\[\]]*))?\]\]');
final RegExp _urlPattern = RegExp(r'https?://[^\s)\]>]+');
final RegExp _amount = RegExp(
  r'^[¥￥]?\s*(\d[\d,]*(?:\.\d+)?)\s*(?:[^\d\s,.]{1,6})?$',
  caseSensitive: false,
);
final RegExp _quantity = RegExp(r'^[×xX]?\s*(\d+)\s*(?:個|件|盒|包|瓶)?$');

/// 地點原文裡的景點連結（`[[…]]` 的內文，含別名）
List<String> placeLinksOf(String? place) => [
  for (final m in _wikilink.allMatches(place ?? ''))
    m.group(0)!.substring(2, m.group(0)!.length - 2),
];

/// 欄位值裡的圖片連結（`![[…]]`、`[[…]]`）的路徑，不含尺寸
List<String> _imagesOf(String value) => [
  for (final link in placeLinksOf(value))
    if (parseLinktext(link).path case final path when isImagePath(path)) path,
];

List<String> _urlsOf(String value) => [
  for (final m in _urlPattern.allMatches(value)) m.group(0)!,
];

/// 地點原文拿掉景點連結之後剩下的純文字（用頓號、逗號分隔；名稱裡的空白保留）
String placePlainTextOf(String? place) => (place ?? '')
    .replaceAll(_wikilink, '、')
    .split(RegExp(r'[、，,]'))
    .map((t) => t.trim())
    .where((t) => t.isNotEmpty)
    .join('、');

/// 連結文字（`路徑#景點|別名`）顯示用的名稱
String placeLinkLabel(String link) {
  final bar = link.indexOf('|');
  if (bar >= 0 && bar < link.length - 1) return link.substring(bar + 1).trim();
  final target = bar >= 0 ? link.substring(0, bar) : link;
  return target.contains('#') ? target.split('#').last : target;
}

/// 把連結與純文字組回地點原文，連結之間用「、」
String composePlace(List<String> links, String plain) => [
  for (final l in links) '[[$l]]',
  if (plain.trim().isNotEmpty) plain.trim(),
].join('、');

/// 把 [text] 裡的景點連結換成名稱
String cleanLinks(String text) => text.replaceAllMapped(_wikilink, (m) {
  final alias = m.group(2);
  if (alias != null && alias.isNotEmpty) return alias;
  final target = m.group(1)!;
  return target.contains('#') ? target.split('#').last : target;
}).trim();

double? _parseYen(String value) {
  final m = _amount.firstMatch(value.trim());
  return m == null ? null : parseAmount(m.group(1));
}

final RegExp _isoDate = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})');

/// `2027-03-12`（也接受 `/`）；不是有效日期回傳 null
DateTime? _parseDate(String value) {
  final m = _isoDate.firstMatch(value.trim());
  return m == null ? null : validDate(m.group(1)!, m.group(2)!, m.group(3)!);
}

/// 明確寫「還沒收款」的值；「是」與這些以外的（例如 `部分`）不認得
bool _isNo(String value) {
  const no = ['', '否', 'no', 'false', 'n', '未', '未收', '✗', '❌'];
  return no.contains(value.trim().toLowerCase());
}

/// 沒打 `https://` 的網址（`example.com/tea`）補上，存進檔案後才認得出來
String _withScheme(String url) {
  final u = url.trim();
  return RegExp(r'^[\w-]+(\.[\w-]+)+([/?#]\S*)?$').hasMatch(u)
      ? 'https://$u'
      : u;
}

bool _parseYes(String value) {
  const yes = ['是', 'yes', 'true', 'y', 'x', '✓', '✔', '✅', '已收'];
  return yes.contains(value.trim().toLowerCase());
}

/// 代購區塊裡的一筆項目。寫法：最上層 `- [ ] 品名`，底下縮排 `欄位：值`。
///
/// ```
/// - [ ] 小林製藥 退熱貼
///   - 委託：小明
///   - 數量：2
///   - 單項預算：¥1,000
///   - 地點：[[景點-東京#松本清]]
///   - 網址：https://example.com/item
///   - 備註：藍色包裝
/// ```
///
/// 沒有核取方塊的最上層項目（舊寫法）也算一筆，[hasCheckbox] 為 false。
/// 不認得的子行、重複的委託／地點／備註放進 [notes]，改寫時原樣保留。
@immutable
class ShoppingItem {
  /// 項目行在 [DayBody.blocks] 的 index
  final int index;

  /// 項目行的原文（不含換行字元），給「改的是不是畫面上那一筆」比對用
  final String line;
  final bool hasCheckbox;
  final bool done;

  /// 品名（景點連結已換成名稱）
  final String name;
  final String? client;

  /// 數量，沒寫為 1
  final int quantity;

  /// 預算（單價，日幣）
  final double? budget;

  /// 實際付的金額（單價，日幣）
  final double? paid;

  /// 整筆實付的總額（`實付總額：`，選填）；有寫就以它為準，沒寫由 [paid] × 數量算
  final double? paidSum;

  /// 地點原文（可能含 `[[景點連結]]`）
  final String? place;

  /// [place] 的顯示名稱（連結換成名稱）
  final String? placeName;

  /// 預計哪一天買（`日期：2027-03-12`）；沒寫就是還沒定哪天
  final DateTime? date;
  final List<String> urls;

  /// 參考圖片的路徑（`圖片：![[…]]`，不含 `|尺寸`），依出現順序
  final List<String> images;
  final bool received;
  final String? remark;

  /// 不認得的子行文字
  final List<String> notes;

  const ShoppingItem({
    required this.index,
    required this.line,
    required this.hasCheckbox,
    required this.done,
    required this.name,
    this.client,
    this.quantity = 1,
    this.budget,
    this.paid,
    this.paidSum,
    this.place,
    this.placeName,
    this.date,
    this.urls = const [],
    this.images = const [],
    this.received = false,
    this.remark,
    this.notes = const [],
  });

  /// [place] 裡的景點連結（`[[…]]` 的內文），依出現順序。多個候選景點就有多個。
  List<String> get placeLinks => placeLinksOf(place);

  /// 預算總額（單價 × 數量）
  double? get budgetTotal => budget == null ? null : budget! * quantity;

  /// 應收，收款的基準值：有 [paidSum] 用它，否則實付（單價）× 數量；都沒有為 null
  double? get paidTotal => paidSum ?? (paid == null ? null : paid! * quantity);

  /// 實付單價：有寫 [paid] 用它，只寫了 [paidSum] 就用總額 ÷ 數量（可能除不盡，僅供顯示）
  double? get paidEach =>
      paid ?? (paidSum == null ? null : paidSum! / quantity);
}

ShoppingItem? _itemAt(DayBody body, int index) {
  final block = body.blocks[index];
  if (!block.isItem || body.depthOf(index) != 0) return null;
  final text = block.text;
  final box = _checkbox.firstMatch(text);
  final rawName = box == null ? text : text.substring(box.end);
  final end = body.unitEnd(index);

  String? client, place, remark;
  DateTime? date;
  int quantity = 1;
  double? budget, paid, paidSum;
  var received = false;
  final urls = <String>[];
  final images = <String>[];
  final notes = <String>[];
  for (var j = index + 1; j < end; j++) {
    if (body.depthOf(j) != 1) {
      // 更深的行屬於上一個欄位（例如多行備註），不當成獨立欄位
      final t = body.blocks[j].text.trim();
      if (t.isNotEmpty && body.blocks[j].isItem) notes.add(t);
      continue;
    }
    final t = body.blocks[j].text.trim();
    final m = _field.firstMatch(t);
    final field = m == null ? null : _fieldOf(m.group(1)!);
    final value = m?.group(2)!.trim() ?? '';
    switch (field) {
      case _Field.client when value.isNotEmpty && client == null:
        client = value;
      case _Field.quantity:
        final q = _quantity.firstMatch(value);
        final n = q == null ? null : int.tryParse(q.group(1)!);
        if (n != null && n > 0) quantity = n;
      case _Field.budget:
        budget = _parseYen(value) ?? budget;
      case _Field.paid:
        paid = _parseYen(value) ?? paid;
      case _Field.paidSum:
        paidSum = _parseYen(value) ?? paidSum;
      case _Field.place when value.isNotEmpty && place == null:
        place = value;
      case _Field.date:
        date = _parseDate(value) ?? date;
      case _Field.url:
        urls.addAll(_urlsOf(value));
      case _Field.image when _imagesOf(value).isNotEmpty:
        images.addAll(_imagesOf(value));
      case _Field.received:
        received = _parseYes(value);
      case _Field.remark when value.isNotEmpty && remark == null:
        remark = value;
      default:
        if (t.isNotEmpty) notes.add(t);
    }
  }
  return ShoppingItem(
    index: index,
    line: block.lines.first,
    hasCheckbox: box != null,
    done: box != null && box.group(1)!.toLowerCase() == 'x',
    name: cleanLinks(rawName),
    client: client,
    quantity: quantity,
    budget: budget,
    paid: paid,
    paidSum: paidSum,
    place: place,
    placeName: place == null ? null : cleanLinks(place),
    date: date,
    urls: urls,
    images: images,
    received: received,
    remark: remark,
    notes: notes,
  );
}

/// 代購項目底下舊寫法的 `預算：`、`實付：` 改成 `單項預算：`、`單項實付：`（金額不動，
/// 冒號、縮排、其他行原樣保留）。回傳新內容與改了幾行；已經是新寫法的不動，所以可重跑。
({DayBody body, int count}) renameLegacyShoppingFields(DayBody body) {
  var result = body;
  var count = 0;
  for (var i = 0; i < result.blocks.length; i++) {
    if (_itemAt(result, i) == null) continue;
    final end = result.unitEnd(i);
    for (var j = i + 1; j < end; j++) {
      if (result.depthOf(j) != 1) continue;
      final text = result.blocks[j].text;
      final m = _field.firstMatch(text.trim());
      final key = m?.group(1)!;
      final f = key == null ? null : _fieldOf(key);
      if (f != _Field.budget && f != _Field.paid) continue;
      // 沒有金額的行（例如 `預算：看情況`）不當成欄位，不動
      if (_parseYen(m!.group(2)!.trim()) == null) continue;
      if (key!.trim().toLowerCase() == f!.label) continue;
      result = result.setItemText(j, text.replaceFirst(key.trim(), f.label));
      count++;
    }
  }
  return (body: result, count: count);
}

/// 代購區塊內容裡的所有項目（依原文順序）
List<ShoppingItem> shoppingItemsOf(DayBody body) => [
  for (var i = 0; i < body.blocks.length; i++) ?_itemAt(body, i),
];

/// 代購區塊的內容 [sectionBody]（標題之後的文字）；沒有區塊傳 null 得到空清單
List<ShoppingItem> shoppingItemsOfSection(String? sectionBody) =>
    sectionBody == null
    ? const []
    : shoppingItemsOf(DayBody.parse(sectionBody));

/// 一份代購項目的草稿（新增與編輯表單用）。空字串與 null 都視為沒有。
@immutable
class ShoppingDraft {
  final String name;
  final String? client;
  final int quantity;
  final double? budget;
  final double? paid;
  final double? paidSum;
  final String? place;
  final DateTime? date;
  final List<String> urls;
  final List<String> images;
  final bool received;
  final String? remark;

  const ShoppingDraft({
    required this.name,
    this.client,
    this.quantity = 1,
    this.budget,
    this.paid,
    this.paidSum,
    this.place,
    this.date,
    this.urls = const [],
    this.images = const [],
    this.received = false,
    this.remark,
  });

  /// 只換「已收款」，其餘照舊
  ShoppingDraft withReceived(bool value) => _with(received: value);

  /// 只換圖片，其餘照舊
  ShoppingDraft withImages(List<String> value) => _with(images: value);

  ShoppingDraft _with({bool? received, List<String>? images}) => ShoppingDraft(
    name: name,
    client: client,
    quantity: quantity,
    budget: budget,
    paid: paid,
    paidSum: paidSum,
    place: place,
    date: date,
    urls: urls,
    images: images ?? this.images,
    received: received ?? this.received,
    remark: remark,
  );

  factory ShoppingDraft.fromItem(ShoppingItem item) => ShoppingDraft(
    name: item.name,
    client: item.client,
    quantity: item.quantity,
    budget: item.budget,
    paid: item.paid,
    paidSum: item.paidSum,
    place: item.place,
    date: item.date,
    urls: item.urls,
    images: item.images,
    received: item.received,
    remark: item.remark,
  );
}

String _amountText(double v) => formatAmount(v);

/// 草稿裡各欄位要寫的值（null 表示不寫這個欄位）
Map<_Field, List<String>> _wanted(ShoppingDraft d) {
  String? clean(String? s) {
    final t = s?.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    return t == null || t.isEmpty ? null : t;
  }

  return {
    if (clean(d.client) != null) _Field.client: [clean(d.client)!],
    if (d.quantity != 1) _Field.quantity: ['${d.quantity}'],
    if (d.budget != null) _Field.budget: [_amountText(d.budget!)],
    if (d.paid != null) _Field.paid: [_amountText(d.paid!)],
    if (d.paidSum != null) _Field.paidSum: [_amountText(d.paidSum!)],
    if (clean(d.place) != null) _Field.place: [clean(d.place)!],
    if (d.date != null) _Field.date: [isoDate(d.date!)],
    if (d.urls.isNotEmpty) _Field.url: [for (final u in d.urls) _withScheme(u)],
    if (d.images.isNotEmpty)
      _Field.image: [for (final path in d.images) '![[$path]]'],
    if (d.received) _Field.received: ['是'],
    if (clean(d.remark) != null) _Field.remark: [clean(d.remark)!],
  };
}

/// 某個欄位現有那一行（們）的值，是否已經等於要寫的值（寫法不同也算相同）
bool _sameValue(_Field f, String existing, String wanted) => switch (f) {
  _Field.budget ||
  _Field.paid ||
  _Field.paidSum => _parseYen(existing) == _parseYen(wanted),
  _Field.quantity =>
    _quantity.firstMatch(existing)?.group(1) ==
        _quantity.firstMatch(wanted)?.group(1),
  _Field.received => _parseYes(existing) == _parseYes(wanted),
  _Field.date => _parseDate(existing) == _parseDate(wanted),
  _ => existing.trim() == wanted.trim(),
};

/// 打勾或取消打勾：只動方括號裡那一個字元；舊寫法（沒有核取方塊）會補上 `[ ] `／`[x] `。
DayBody setShoppingDone(DayBody body, int index, bool done) {
  final item = _itemAt(body, index);
  assert(item != null);
  if (item == null || item.hasCheckbox && item.done == done) return body;
  final text = body.blocks[index].text;
  final mark = done ? 'x' : ' ';
  return body.setItemText(
    index,
    item.hasCheckbox ? '[$mark]${text.substring(3)}' : '[$mark] $text',
  );
}

/// 用 [draft] 改 [index] 的項目：品名與欄位只動有變動的行，其餘（不認得的子行、
/// 沒變的欄位、核取方塊）原樣保留；新欄位加在最後一個認得的欄位後面。
DayBody setShoppingItem(DayBody body, int index, ShoppingDraft draft) {
  final item = _itemAt(body, index);
  assert(item != null);
  if (item == null) return body;

  var result = body;
  if (draft.name.trim().isNotEmpty && draft.name.trim() != item.name) {
    final text = body.blocks[index].text;
    final box = _checkbox.firstMatch(text);
    final head = box == null ? '' : text.substring(0, box.end);
    final clean = draft.name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    result = result.setItemText(index, '$head$clean');
  }

  final end = result.unitEnd(index);
  final childIndent = end > index + 1
      ? result.blocks[index + 1].indent
      : '${result.blocks[index].indent}${result.indentUnit}';
  final marker = end > index + 1 ? result.blocks[index + 1].marker : '- ';

  // 把子行整理成「欄位行」與其他行，欄位行以標準順序處理
  final lines = <({String line, _Field? field, String value, int depth})>[];
  for (var j = index + 1; j < end; j++) {
    final b = result.blocks[j];
    final m = result.depthOf(j) == 1 ? _field.firstMatch(b.text.trim()) : null;
    lines.add((
      line: b.lines.first,
      field: m == null ? null : _fieldOf(m.group(1)!),
      value: m?.group(2)!.trim() ?? '',
      depth: result.depthOf(j),
    ));
  }

  final wanted = _wanted(draft);
  final out = <String>[];
  final written = <_Field>{};
  final seenText = <_Field>{};
  var lastFieldAt = -1;
  for (final l in lines) {
    final f = l.field;
    if (f == null || l.depth != 1) {
      out.add(l.line);
      continue;
    }
    // 文字欄位沒寫值（例如 `備註：` 底下接多行），或已經有一行了：當成說明，原樣保留
    final isText = switch (f) {
      _Field.client || _Field.place || _Field.remark => true,
      _ => false,
    };
    if (isText && (l.value.isEmpty || seenText.contains(f))) {
      out.add(l.line);
      continue;
    }
    if (isText) seenText.add(f);
    // 可以有很多個的欄位（網址、圖片）這一行有哪些；其他欄位是 null
    final many = switch (f) {
      _Field.url => _urlsOf(l.value),
      _Field.image => [for (final path in _imagesOf(l.value)) '![[$path]]'],
      _ => null,
    };
    // 沒有網址的「網址」行（例如 `網址：店員會傳`）也不動，圖片也一樣
    if (many != null && many.isEmpty) {
      out.add(l.line);
      continue;
    }
    final want = wanted[f];
    if (want == null) {
      // 沒有要寫這個欄位：數量 1 與未收款本來就是預設，現有的行也拿掉
      // 但不認得值的行（例如 `預算：看情況`）保留
      final recognized = switch (f) {
        _Field.budget ||
        _Field.paid ||
        _Field.paidSum => _parseYen(l.value) != null,
        _Field.quantity => _quantity.hasMatch(l.value),
        _Field.date => _parseDate(l.value) != null,
        _Field.received => _parseYes(l.value) || _isNo(l.value),
        _ => true,
      };
      if (!recognized) out.add(l.line);
      continue;
    }
    if (many != null) {
      // 整組比對：現有每行保留還在清單裡的，其餘拿掉；清單裡多的加在後面
      if (many.every(want.contains)) {
        for (final v in many) {
          wanted[f] = [...wanted[f]!]..remove(v);
        }
        out.add(l.line);
        lastFieldAt = out.length - 1;
      }
      continue;
    }
    if (written.contains(f)) continue; // 重複的欄位行拿掉
    written.add(f);
    out.add(
      _sameValue(f, l.value, want.first)
          ? l.line
          : '$childIndent$marker${f.label}：${want.first}',
    );
    lastFieldAt = out.length - 1;
  }
  // 還沒寫出的欄位（含網址、圖片的剩餘項目），依標準順序加在最後一個欄位行之後
  final pending = <String>[
    for (final f in _Field.values)
      if (!written.contains(f))
        for (final v in wanted[f] ?? const <String>[])
          if (v.isNotEmpty) '$childIndent$marker${f.label}：$v',
  ];
  out.insertAll(lastFieldAt + 1, pending);

  final before = [for (final l in lines) l.line];
  if (listEquals(before, out)) return result;
  return result.replaceChildren(index, out);
}

/// 只改 [index] 的「已收款」。其他欄位用檔案裡現在的值：畫面開著時同步進來的
/// 內容（例如電腦加的圖片）不會被畫面上的舊資料蓋掉。
DayBody setShoppingReceived(DayBody body, int index, bool received) {
  final item = _itemAt(body, index);
  assert(item != null);
  if (item == null) return body;
  return setShoppingItem(
    body,
    index,
    ShoppingDraft.fromItem(item).withReceived(received),
  );
}

/// [index] 的項目現在有的圖片，拿掉 [removed]、最後加上 [added]。
/// 和 [setShoppingReceived] 一樣從檔案現在的內容算，不動同步進來的圖片。
List<String> mergeShoppingImages(
  DayBody body,
  int index, {
  required Iterable<String> removed,
  required Iterable<String> added,
}) => [
  for (final path in _itemAt(body, index)?.images ?? const <String>[])
    if (!removed.contains(path)) path,
  ...added,
];

/// 在區塊最後新增一筆（未買），回傳新的內容與新項目的 index
({DayBody body, int index}) addShoppingItem(DayBody body, ShoppingDraft draft) {
  final tops = shoppingItemsOf(body);
  final after = tops.isEmpty ? null : tops.last.index;
  final name = draft.name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  var result = body.insertItemAfter(after, '[ ] $name');
  final index = body.insertedIndex(after);
  result = setShoppingItem(result, index, draft);
  return (body: result, index: index);
}

/// 確認 [index] 的那一行還是 [line]（畫面上看到的），才套用 [edit]；否則丟 [ShoppingChangedException]
DayBody Function(DayBody) onShoppingItem(
  int index,
  String line,
  DayBody Function(DayBody body, int index) edit,
) => (body) {
  final item = index < body.blocks.length ? _itemAt(body, index) : null;
  if (item == null || item.line.trim() != line.trim()) {
    throw const ShoppingChangedException();
  }
  return edit(body, index);
};

/// 把代購區塊的內容換成 [change] 的結果，其餘字元不動。
/// 沒有代購區塊或檔案裡找不到時丟 [ShoppingSectionMissingException]；同名區塊出現多次丟 [ShoppingChangedException]。
String updateShoppingSection({
  required String content,
  required VaultSchema schema,
  required DayBody Function(DayBody body) change,
}) {
  final heading = schema.itinerary.shoppingHeading;
  if (heading == null) throw const ShoppingSectionMissingException(null);
  final sections = findTextSections(
    content,
    schema,
  ).where((s) => s.heading == heading).toList();
  if (sections.length > 1) throw const ShoppingChangedException();
  if (sections.isEmpty) throw ShoppingSectionMissingException(heading);
  final section = sections.single;
  final next = change(DayBody.parse(sectionBodyOf(section))).toText();
  return replaceBodyAfterHeader(
    content: content,
    start: section.start,
    end: section.end,
    raw: section.raw,
    body: next,
  );
}

/// 委託人的選項：名單（`委託人.md` 的名字）在前，再加上項目裡出現過的名字，去重
List<String> clientChoices(
  Iterable<String> roster,
  Iterable<ShoppingItem> items,
) {
  final seen = <String>{};
  return [
    for (final n in [...roster, for (final i in items) ?i.client])
      if (n.trim().isNotEmpty && seen.add(n.trim())) n.trim(),
  ];
}

/// 解析 `委託人.md`：只認項目符號開頭的行（`- 小明`，`*`、`+` 也可以），名字後面可接 `：備註`；
/// 標題、一般說明文字、空行、`---` 與 frontmatter 都略過，所以檔案裡可以寫說明。
List<String> parseClientRoster(String text) {
  final names = <String>[];
  var inFrontmatter = false;
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (i == 0 && line == '---') {
      inFrontmatter = true;
      continue;
    }
    if (inFrontmatter) {
      if (line == '---') inFrontmatter = false;
      continue;
    }
    final bullet = RegExp(r'^[-*+]\s+(.*)$').firstMatch(line);
    if (bullet == null) continue;
    var name = bullet.group(1)!.replaceFirst(RegExp(r'^\[[ xX]\]\s*'), '');
    final colon = name.indexOf(RegExp(r'[:：]'));
    if (colon >= 0) name = name.substring(0, colon);
    name = cleanLinks(name);
    if (name.isNotEmpty && !names.contains(name)) names.add(name);
  }
  return names;
}

/// 把 [name] 加進 `委託人.md` 的內容 [content]（檔案還不存在傳 null）：
/// 已經在名單裡就原樣回傳；否則在最後加一行 `- 名字`，沿用原本的換行字元。
String rosterWithClient(String? content, String name) {
  final clean = name.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  if (content == null) return '# 委託人\n\n- $clean\n';
  if (parseClientRoster(content).contains(clean)) return content;
  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final base = content.trimRight();
  return '$base$nl- $clean$nl';
}

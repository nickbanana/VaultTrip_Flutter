import '../../models/item_views.dart';
import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../itinerary/day_places.dart';
import '../itinerary/day_sections.dart';
import '../itinerary/expenses.dart';
import '../schema/day_body.dart';
import '../../models/budget.dart' show formatAmount;
import '../schema/shopping_list.dart';
import '../schema/stay_list.dart' show confirmationKeys;
import '../wikilink/wikilink_resolver.dart';
import 'export_options.dart';

/// 把 `[[…]]` 裡的文字對到景點清單裡的景點；對不到回傳 null
typedef PlaceLookup = ListedPlace? Function(WikiLinkTarget target);

/// 依旅途所有景點清單建立 [PlaceLookup]
PlaceLookup buildPlaceLookup({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
}) {
  final byFile = <String, List<ListedPlace>>{
    for (final note in notes.whereType<LocationNote>())
      note.filePath: listedPlacesOf(note, schema),
  };
  return (target) {
    if (!target.subpath.startsWith('#')) return null;
    final file = index.resolve(target.path);
    if (file == null) return null;
    final heading = target.subpath.substring(1);
    return byFile[file]
        ?.where((p) => headingMatches(p.name, heading))
        .firstOrNull;
  };
}

final RegExp _wikilink = RegExp(r'\[\[([^\[\]]+)\]\]');
final RegExp _mdLink = RegExp(r'\[([^\[\]]*)\]\((https?://[^)\s]+)\)');
final RegExp _otherMdLink = RegExp(r'\[([^\[\]]+)\]\([^)\s]*\)');
final RegExp _checkbox = RegExp(r'^\[[ xX]\][ \t]+');
final RegExp _field = RegExp(r'^([^:：]+)[:：]');

/// 一天的純文字輸出（貼 LINE 給家人看）：沒有 markdown 與 wikilink 語法，
/// 引用景點換成名稱（可附地址與地圖連結），方案與備案依選項取捨。
///
/// 純函式：只讀傳進來的資料。[date] 沒有時（標題沒有日期角色）略過「其他區塊」。
String exportDayText({
  required DayItemView day,
  required DayBody body,
  required DayExportOptions options,
  required ExpenseSchema expenseSchema,
  PlaceLookup? lookup,
  List<DaySection> sections = const [],
  List<ShoppingItem> shopping = const [],
}) {
  final out = <String>[day.title.replaceFirst(RegExp(r'^#+\s*'), '').trim()];
  final renderer = _Renderer(body, options, expenseSchema, lookup);
  final plans = body.plansOf();
  if (plans == null) {
    renderer.range(0, body.blocks.length, 0);
  } else {
    for (final i in plans.sharedIndexes) {
      renderer.range(i, body.unitEnd(i), 0);
    }
    renderer.plans(plans);
  }
  out.addAll(renderer.lines);

  if (options.includeSections) {
    for (final s in sections) {
      // 代購區塊不輸出原文，由 includeShopping 另外輸出
      if (s.isShopping) continue;
      final text = _sectionText(s, options, expenseSchema, lookup);
      if (text.isEmpty) continue;
      out
        ..add('')
        ..add(s.heading)
        ..add(text);
    }
  }
  if (options.includeShopping) {
    final block = exportShoppingText(shopping, options);
    if (block.isNotEmpty) out.addAll(['', block]);
  }
  return out.join('\n').trimRight();
}

/// 代購清單的純文字：依委託人分組（沒有委託人的是「自己」），每筆一行，
/// 品名、數量、地點、預計日期與已買狀態；[DayExportOptions.includeShoppingPrices] 開啟才附預算與實付；
/// 參考網址另起一行。已收款不輸出。沒有項目回傳空字串。
String exportShoppingText(
  List<ShoppingItem> items,
  DayExportOptions options, {
  bool showDate = false,
}) {
  final shown = [
    for (final i in items)
      if (i.hasCheckbox) i,
  ];
  if (shown.isEmpty) return '';
  final byClient = <String, List<ShoppingItem>>{};
  for (final i in shown) {
    byClient.putIfAbsent(i.client ?? '自己', () => []).add(i);
  }
  final keys = byClient.keys.where((k) => k != '自己').toList();
  if (byClient.containsKey('自己')) keys.add('自己');
  String yen(double v) => '¥${formatAmount(v)}';
  final lines = <String>['代購清單'];
  for (final k in keys) {
    lines.add(k);
    for (final i in byClient[k]!) {
      final extras = [
        ?i.placeName,
        if (showDate && i.date != null) '${i.date!.month}/${i.date!.day}',
        if (options.includeShoppingPrices && i.budget != null)
          '預算 ${yen(i.budget!)}',
        if (options.includeShoppingPrices && i.paid != null)
          '實付 ${yen(i.paid!)}',
        ?i.remark,
      ];
      final qty = i.quantity == 1 ? '' : ' ×${i.quantity}';
      final tail = extras.isEmpty ? '' : '（${extras.join('，')}）';
      lines.add('・${i.name}$qty$tail${i.done ? '［已買］' : ''}');
      for (final u in i.urls) {
        lines.add('  $u');
      }
    }
  }
  return lines.join('\n');
}

String _sectionText(
  DaySection s,
  DayExportOptions options,
  ExpenseSchema expenseSchema,
  PlaceLookup? lookup,
) {
  final source = s.matched ?? s.text;
  final body = DayBody.parse(source);
  final renderer = _Renderer(body, options, expenseSchema, lookup);
  renderer.range(0, body.blocks.length, 0);
  return renderer.lines.join('\n');
}

class _Renderer {
  final DayBody body;
  final DayExportOptions options;
  final ExpenseSchema expenseSchema;
  final PlaceLookup? lookup;
  final List<String> lines = [];

  /// 所有備案項目的 index
  late final Set<int> _alternatives = {
    for (var i = 0; i < body.blocks.length; i++)
      for (final a in body.alternativesOf(i)) a.index,
  };

  _Renderer(this.body, this.options, this.expenseSchema, this.lookup);

  void plans(DayPlans plans) {
    final adopted = plans.plans.where((p) => p.adopted).toList();
    final shown =
        options.planMode == PlanExportMode.adoptedOnly && adopted.isNotEmpty
        ? adopted
        : plans.plans;
    for (final plan in shown) {
      _plan(plan, 0);
    }
  }

  void _plan(DayPlan plan, int depth) {
    final head = StringBuffer('Plan ${plan.id}');
    if (plan.condition != null) head.write('（${plan.condition}）');
    head.write('：${_clean(plan.title)}');
    if (plan.adopted && options.planMode == PlanExportMode.all) {
      head.write('［已採用］');
    }
    lines.add('${_indent(depth)}${head.toString().trimRight()}');
    final subs = {for (final s in plan.subPlans) s.index: s};
    final adoptedSub = plan.subPlans.where((s) => s.adopted).firstOrNull;
    final end = body.planEnd(plan);
    var k = plan.index + 1;
    while (k < end) {
      final unitEnd = body.unitEnd(k).clamp(k + 1, end);
      final sub = subs[k];
      if (sub != null) {
        if (options.planMode == PlanExportMode.all ||
            adoptedSub == null ||
            sub.adopted) {
          _plan(sub, depth + 1);
        }
      } else {
        range(k, unitEnd, depth + 1);
      }
      k = unitEnd;
    }
  }

  /// 輸出 block [from, to)；[from] 的縮排對到輸出的 [base] 層，其餘依縮排差距
  void range(int from, int to, int base) {
    if (from >= to) return; // 只有標題、沒有內容的一天
    final origin = body.blocks[from].isItem ? body.depthOf(from) : 0;
    var k = from;
    while (k < to) {
      final block = body.blocks[k];
      if (!block.isItem) {
        for (final l in block.lines) {
          if (l.trim().isNotEmpty) lines.add('${_indent(base)}${_clean(l)}');
        }
        k++;
        continue;
      }
      if (_skip(k) ||
          (!options.includeAlternatives && _alternatives.contains(k))) {
        k = body.unitEnd(k).clamp(k + 1, to);
        continue;
      }
      final depth = (base + body.depthOf(k) - origin).clamp(0, 99);
      final text = options.includeTimes ? block.text : block.body;
      lines.add('${_indent(depth)}${depth == 0 ? '・' : '- '}${_clean(text)}');
      k++;
    }
  }

  bool _skip(int i) {
    final text = body.blocks[i].text;
    if (!options.includeExpenses &&
        parseExpenseText(text, expenseSchema) != null) {
      return true;
    }
    if (!options.includeBookingCodes) {
      final key = _field.firstMatch(text.trim())?.group(1)?.trim();
      if (key != null && confirmationKeys.contains(key.toLowerCase())) {
        return true;
      }
    }
    return false;
  }

  String _indent(int depth) => '  ' * depth;

  /// 去掉 markdown 與 wikilink 語法：景點換成名稱（依選項附地址與連結），
  /// `[文字](網址)` 換成「文字 網址」，核取方塊與粗體記號拿掉
  String _clean(String raw) {
    var text = raw.trim().replaceFirst(_checkbox, '');
    final extras = <String>[];
    text = text.replaceAllMapped(_wikilink, (m) {
      final target = parseLinktext(m.group(1)!);
      final place = lookup?.call(target);
      final name =
          target.alias ??
          (target.subpath.startsWith('#')
              ? target.subpath.substring(1).split('#').first
              : target.path);
      if (place != null && options.placeStyle == PlaceExportStyle.withDetails) {
        final address = place.view.address?.trim() ?? '';
        final url = _plainUrl(place.view.mapsUrl);
        if (address.isNotEmpty) extras.add('地址：$address');
        if (url != null) extras.add('地圖：$url');
      }
      return name;
    });
    text = text.replaceAllMapped(
      _mdLink,
      (m) => m.group(1)!.isEmpty ? m.group(2)! : '${m.group(1)} ${m.group(2)}',
    );
    text = text.replaceAllMapped(_otherMdLink, (m) => m.group(1)!);
    text = text.replaceAll('**', '').replaceAll('==', '');
    if (extras.isNotEmpty) text = '$text（${extras.join('，')}）';
    return text.trimRight();
  }

  /// 地圖連結欄位可能是 markdown 連結格式；取出網址
  String? _plainUrl(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final md = _mdLink.firstMatch(value);
    if (md != null) return md.group(2);
    return value.startsWith('http') ? value : null;
  }
}

/// 整份行程要輸出的一天
typedef TripExportDay = ({
  DayItemView day,
  DayBody body,
  List<DaySection> sections,
});

/// 整份行程的純文字：旅途標題、每一天（依傳入順序）。
/// 其他區塊只列出「寫到這一天」的項目，整個區塊的全文不重複輸出。
String exportTripText({
  required String title,
  required List<TripExportDay> days,
  required DayExportOptions options,
  required ExpenseSchema expenseSchema,
  PlaceLookup? lookup,
  List<ShoppingItem> shopping = const [],
}) {
  final parts = <String>[title.trim()];
  for (final d in days) {
    parts.add(
      exportDayText(
        day: d.day,
        body: d.body,
        options: options,
        expenseSchema: expenseSchema,
        lookup: lookup,
        sections: [
          for (final s in d.sections)
            if (s.matched != null) s,
        ],
      ),
    );
  }
  if (options.includeShopping) {
    final block = exportShoppingText(shopping, options, showDate: true);
    if (block.isNotEmpty) parts.add(block);
  }
  return parts.join('\n\n').trimRight();
}

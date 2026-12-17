import 'package:flutter/services.dart';
import 'package:vault_trip/services/export/pdf_export.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/day_export_options_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/export/day_text_export.dart';
import 'package:vault_trip/services/export/export_options.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show CalendarDay, collectCalendarDays;

/// 開「匯出這一天」
Future<void> openExportDayScreen(
  BuildContext context, {
  required ItineraryNote note,
  required String section,
  required int index,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => ExportDayScreen(note: note, section: section, index: index),
  ),
);

/// 開「匯出整份行程」（這份行程筆記的所有有日期的天）
Future<void> openExportTripScreen(
  BuildContext context, {
  required ItineraryNote note,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => ExportDayScreen(note: note, section: '', index: null),
  ),
);

/// 匯出一天（[index] 為 null 時是整份行程）的純文字：選要包含的欄位，即時預覽，再分享或複製（貼 LINE 給家人看）
class ExportDayScreen extends ConsumerStatefulWidget {
  final ItineraryNote note;
  final String section;

  /// null：匯出整份行程筆記
  final int? index;

  const ExportDayScreen({
    super.key,
    required this.note,
    required this.section,
    required this.index,
  });

  @override
  ConsumerState<ExportDayScreen> createState() => _ExportDayScreenState();
}

class _ExportDayScreenState extends ConsumerState<ExportDayScreen> {
  ItineraryNote get note => widget.note;
  String get section => widget.section;
  int? get index => widget.index;

  /// 整份行程匯出時，使用者取消勾選的日子（`區塊|序號`）；預設全部都選
  final Set<String> _off = {};

  String _dayKey(CalendarDay d) => '${d.section}|${d.index}';

  ItineraryNote _current() {
    final latest = ref.watch(noteByPathProvider(note.filePath)).value;
    return latest is ItineraryNote ? latest : note;
  }

  String? _preview(DayExportOptions options) {
    final schema = ref.watch(activeSchemaProvider);
    final current = _current();
    if (schema == null) return null;
    final notes = ref.watch(parsedNotesProvider).value?.notes ?? const [];
    final linkIndex = ref.watch(wikiLinkIndexProvider).value;
    final lookup = linkIndex == null
        ? null
        : buildPlaceLookup(notes: notes, schema: schema, index: linkIndex);
    final at = index;
    final shoppingHeading = schema.itinerary.shoppingHeading;
    final shoppingBody = shoppingHeading == null
        ? null
        : current.data[shoppingHeading];
    final allShopping = shoppingItemsOfSection(
      shoppingBody is String ? shoppingBody : null,
    );
    if (at == null) {
      final all = collectCalendarDays([current], schema);
      if (all.isEmpty) return null;
      final days = [
        for (final d in all)
          if (!_off.contains(_dayKey(d)))
            (
              day: d.view,
              body: DayBody.parse(d.view.content ?? ''),
              sections: daySections(current, schema, d.date),
            ),
      ];
      if (days.isEmpty) return '';
      // 取消勾選的日子，預計那天買的代購也不輸出
      final offDates = {
        for (final d in all)
          if (_off.contains(_dayKey(d)))
            DateTime(d.date.year, d.date.month, d.date.day),
      };
      return exportTripText(
        shopping: [
          for (final i in allShopping)
            if (i.date == null || !offDates.contains(i.date)) i,
        ],
        title: current.title,
        days: days,
        options: options,
        expenseSchema: schema.dayItem.expenses,
        lookup: lookup,
      );
    }
    final items = current.data[section];
    if (items is! List || at >= items.length) return null;
    final day = DayItemView(schema.dayItem, items[at] as Map<String, dynamic>);
    final date = day.date;
    return exportDayText(
      day: day,
      body: DayBody.parse(day.content ?? ''),
      options: options,
      expenseSchema: schema.dayItem.expenses,
      lookup: lookup,
      sections: date == null ? const [] : daySections(current, schema, date),
      shopping: date == null
          ? const []
          : [
              for (final i in allShopping)
                if (i.date == DateTime(date.year, date.month, date.day)) i,
            ],
    );
  }

  /// 整份行程匯出時，選哪幾天的區塊
  Widget _dayPicker(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    if (index != null || schema == null) return const SizedBox.shrink();
    final all = collectCalendarDays([_current()], schema);
    final keys = [for (final d in all) _dayKey(d)];
    final picked = keys.where((k) => !_off.contains(k)).length;
    return ExpansionTile(
      key: const Key('export-days'),
      title: Text('選擇日期（$picked / ${all.length} 天）'),
      children: [
        Row(
          children: [
            TextButton(
              key: const Key('export-days-all'),
              onPressed: () => setState(_off.clear),
              child: const Text('全選'),
            ),
            TextButton(
              key: const Key('export-days-none'),
              onPressed: () => setState(() => _off.addAll(keys)),
              child: const Text('全不選'),
            ),
          ],
        ),
        for (final d in all)
          CheckboxListTile(
            key: Key('export-day-${_dayKey(d)}'),
            dense: true,
            title: Text(d.view.title.replaceFirst(RegExp(r'^#+\s*'), '')),
            value: !_off.contains(_dayKey(d)),
            onChanged: (v) => setState(() {
              if (v ?? false) {
                _off.remove(_dayKey(d));
              } else {
                _off.add(_dayKey(d));
              }
            }),
          ),
      ],
    );
  }

  Future<void> _sharePdf(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final sharer = ref.read(noteSharerProvider);
    final title = text.split('\n').first.trim();
    try {
      Uint8List load(ByteData d) =>
          d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
      final font = await rootBundle.load(pdfFontAsset);
      final fallback = await rootBundle.load(pdfFallbackFontAsset);
      final bytes = await buildExportPdf(
        text: text,
        fontBytes: load(font),
        fallbackFontBytes: load(fallback),
        title: title,
      );
      await sharer.shareBytes(
        bytes,
        fileName: '${pdfFileName(title)}.pdf',
        mimeType: 'application/pdf',
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('產生 PDF 失敗：$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(dayExportOptionsProvider);
    final notifier = ref.read(dayExportOptionsProvider.notifier);
    final text = _preview(options);

    Widget toggle(
      String key,
      String label,
      bool value,
      DayExportOptions Function(bool) change, {
      String? subtitle,
    }) => SwitchListTile(
      key: Key('export-$key'),
      title: Text(label),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: value,
      onChanged: (v) => notifier.update(change(v)),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(index == null ? '匯出整份行程' : '匯出這一天'),
        actions: [
          TextButton(
            key: const Key('export-reset'),
            onPressed: notifier.reset,
            child: const Text('還原預設'),
          ),
        ],
      ),
      body: text == null
          ? const Center(child: Text('這一天已經不存在。'))
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                _dayPicker(context),
                toggle(
                  'times',
                  '時間',
                  options.includeTimes,
                  (v) => options.copyWith(includeTimes: v),
                ),
                toggle(
                  'alternatives',
                  '備案班次',
                  options.includeAlternatives,
                  (v) => options.copyWith(includeAlternatives: v),
                ),
                toggle(
                  'sections',
                  '其他區塊',
                  options.includeSections,
                  (v) => options.copyWith(includeSections: v),
                  subtitle: '航班、交通、住宿、備註中寫到這一天的部分',
                ),
                toggle(
                  'codes',
                  '訂房代碼等確認碼',
                  options.includeBookingCodes,
                  (v) => options.copyWith(includeBookingCodes: v),
                ),
                toggle(
                  'expenses',
                  '花費',
                  options.includeExpenses,
                  (v) => options.copyWith(includeExpenses: v),
                ),
                toggle(
                  'shopping',
                  '代購清單',
                  options.includeShopping,
                  (v) => options.copyWith(includeShopping: v),
                  subtitle: index == null ? '全部項目放在最後' : '預計這天買的項目',
                ),
                if (options.includeShopping)
                  toggle(
                    'shopping-prices',
                    '代購金額（預算、實付）',
                    options.includeShoppingPrices,
                    (v) => options.copyWith(includeShoppingPrices: v),
                  ),
                toggle(
                  'place-details',
                  '景點附地址與地圖連結',
                  options.placeStyle == PlaceExportStyle.withDetails,
                  (v) => options.copyWith(
                    placeStyle: v
                        ? PlaceExportStyle.withDetails
                        : PlaceExportStyle.nameOnly,
                  ),
                ),
                toggle(
                  'all-plans',
                  '列出全部方案',
                  options.planMode == PlanExportMode.all,
                  (v) => options.copyWith(
                    planMode: v
                        ? PlanExportMode.all
                        : PlanExportMode.adoptedOnly,
                  ),
                  subtitle: '關閉時，已採用方案以外的方案不輸出',
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: text.isEmpty
                      ? const Text('請至少選一天。', key: Key('export-none'))
                      : SelectableText(text, key: const Key('export-preview')),
                ),
              ],
            ),
      bottomNavigationBar: text == null || text.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('export-copy'),
                        icon: const Icon(Icons.copy),
                        label: const Text('複製'),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await Clipboard.setData(ClipboardData(text: text));
                          messenger.showSnackBar(
                            const SnackBar(content: Text('已複製')),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('export-pdf'),
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('PDF'),
                        onPressed: () => _sharePdf(context, text),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('export-share'),
                        icon: const Icon(Icons.share),
                        label: const Text('分享'),
                        onPressed: () => ref
                            .read(noteSharerProvider)
                            .shareText(text, title: '行程'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/services/export/pdf_export.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/day_export_options_provider.dart';
import 'package:vault_trip/providers/file_saver_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/export/day_text_export.dart';
import 'package:vault_trip/services/export/export_options.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/trip_notes.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show CalendarDay, collectCalendarDays;
import 'package:vault_trip/l10n/app_localizations.dart';

/// 開「匯出這一天」
Future<void> openExportDayScreen(
  BuildContext context, {
  required ItineraryNote note,
  required String section,
  required int index,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => ExportDayScreen(note: note, section: section, index: index),
  ),
);

/// 開「匯出行程」：可以跨行程筆記（一天一個檔案也行）選要匯出哪幾天。
/// 給 [note]（從那份行程進來）時預設只勾那份的天；沒給（從行程導覽進來）預設全選。
Future<void> openExportTripScreen(
  BuildContext context, {
  ItineraryNote? note,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => ExportDayScreen(note: note, section: '', index: null),
  ),
);

/// 匯出一天（[index] 為 null 時是整份行程）的純文字：選要包含的欄位，即時預覽，再分享或複製（貼 LINE 給家人看）
class ExportDayScreen extends ConsumerStatefulWidget {
  /// 單日匯出一定有；整份匯出（[index] 為 null）時是「從哪份行程進來」，可以沒有
  final ItineraryNote? note;
  final String section;

  /// null：匯出整份行程（可跨筆記選天）
  final int? index;

  const ExportDayScreen({
    super.key,
    required this.note,
    required this.section,
    required this.index,
  }) : assert(note != null || index == null);

  @override
  ConsumerState<ExportDayScreen> createState() => _ExportDayScreenState();
}

class _ExportDayScreenState extends ConsumerState<ExportDayScreen> {
  String get section => widget.section;
  int? get index => widget.index;

  /// 整份行程匯出時，使用者勾選的日子（[_dayKey]）。null 表示還沒動過，用預設：
  /// 從某份行程進來只勾那份的天，沒有就全選。日子清單可能晚一點才載入完，所以預設不先算死。
  Set<String>? _custom;

  bool _isOn(CalendarDay d) {
    final custom = _custom;
    if (custom != null) return custom.contains(_dayKey(d));
    final entry = widget.note;
    return entry == null || d.note.filePath == entry.filePath;
  }

  /// 使用者第一次動手：把目前的預設固定成明確的勾選
  Set<String> _materialize(List<CalendarDay> all) => _custom ??= {
    for (final d in all)
      if (_isOn(d)) _dayKey(d),
  };

  String _dayKey(CalendarDay d) => '${d.note.filePath}|${d.section}|${d.index}';

  ItineraryNote _current() {
    final note = widget.note!;
    final latest = ref.watch(noteByPathProvider(note.filePath)).value;
    return latest is ItineraryNote ? latest : note;
  }

  /// 旅途裡所有行程筆記的天（依日期）；整份匯出時用
  List<CalendarDay> _allDays(VaultSchema schema) {
    final fromVault = [
      for (final n in ref.watch(parsedNotesProvider).value?.notes ?? const [])
        if (n is ItineraryNote) n,
    ];
    final entry = widget.note;
    if (entry != null && !fromVault.any((n) => n.filePath == entry.filePath)) {
      fromVault.add(entry);
    }
    return collectCalendarDays(fromVault, schema);
  }

  String _tripTitle(List<CalendarDay> picked) {
    final files = {for (final d in picked) d.note.filePath};
    if (files.length == 1) return picked.first.note.title;
    return '行程 ${formatDate(picked.first.date)}–${formatDate(picked.last.date)}';
  }

  String? _preview(DayExportOptions options) {
    final schema = ref.watch(activeSchemaProvider);
    if (schema == null) return null;
    final notes = ref.watch(parsedNotesProvider).value?.notes ?? const [];
    final linkIndex = ref.watch(wikiLinkIndexProvider).value;
    final lookup = linkIndex == null
        ? null
        : buildPlaceLookup(notes: notes, schema: schema, index: linkIndex);
    final at = index;

    // 獨立的代購清單筆記整個旅途共用；行程筆記裡舊寫法的代購區塊跟著該行程
    List<ShoppingItem> shoppingOf(Iterable<ItineraryNote> itineraries) => [
      for (final n in shoppingNotes(notes, schema))
        ...shoppingItemsOfSection(shoppingBodyOf(n, schema)),
      for (final n in itineraries)
        ...shoppingItemsOfSection(shoppingBodyOf(n, schema)),
    ];

    if (at == null) {
      final all = _allDays(schema);
      if (all.isEmpty) return null;
      final picked = [
        for (final d in all)
          if (_isOn(d)) d,
      ];
      if (picked.isEmpty) return '';
      final days = [
        for (final d in picked)
          (
            day: d.view,
            body: DayBody.parse(d.view.content ?? ''),
            sections: withOtherStays(
              daySections(d.note, schema, d.date),
              tripNotesWith(notes, d.note),
              schema,
              d.date,
              mentionedOnly: true,
            ),
          ),
      ];
      // 取消勾選的日子，預計那天買的代購也不輸出；沒有勾任何一天的筆記，代購也不輸出
      final offDates = {
        for (final d in all)
          if (!_isOn(d)) DateTime(d.date.year, d.date.month, d.date.day),
      };
      final pickedNotes = {for (final d in picked) d.note};
      return exportTripText(
        shopping: [
          for (final i in shoppingOf(pickedNotes))
            if (i.date == null || !offDates.contains(i.date)) i,
        ],
        title: _tripTitle(picked),
        days: days,
        options: options,
        expenseSchema: schema.dayItem.expenses,
        lookup: lookup,
      );
    }
    final current = _current();
    final allShopping = shoppingOf([current]);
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
      sections: date == null
          ? const []
          : withOtherStays(
              daySections(current, schema, date),
              tripNotesWith(notes, current),
              schema,
              date,
            ),
      shopping: date == null
          ? const []
          : [
              for (final i in allShopping)
                if (i.date == DateTime(date.year, date.month, date.day)) i,
            ],
    );
  }

  /// 整份行程匯出時，選哪幾天（可跨行程筆記）
  Widget _dayPicker(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    if (index != null || schema == null) return const SizedBox.shrink();
    final all = _allDays(schema);
    final keys = [for (final d in all) _dayKey(d)];
    final picked = all.where(_isOn).length;
    final multiNotes = {for (final d in all) d.note.filePath}.length > 1;
    final entry = widget.note;
    return ExpansionTile(
      key: const Key('export-days'),
      title: Text(
        AppLocalizations.of(context).exportPickDates(picked, all.length),
      ),
      children: [
        Wrap(
          children: [
            TextButton(
              key: const Key('export-days-all'),
              onPressed: () => setState(() => _custom = {...keys}),
              child: Text(AppLocalizations.of(context).commonSelectAll),
            ),
            TextButton(
              key: const Key('export-days-none'),
              onPressed: () => setState(() => _custom = {}),
              child: Text(AppLocalizations.of(context).commonSelectNone),
            ),
            if (entry != null && multiNotes)
              TextButton(
                key: const Key('export-days-this-note'),
                onPressed: () => setState(() => _custom = null),
                child: Text(AppLocalizations.of(context).exportOnlyThisTrip),
              ),
          ],
        ),
        for (final d in all)
          CheckboxListTile(
            key: Key('export-day-${_dayKey(d)}'),
            dense: true,
            title: Text(d.view.title.replaceFirst(RegExp(r'^#+\s*'), '')),
            subtitle: multiNotes ? Text(d.note.title) : null,
            value: _isOn(d),
            onChanged: (v) => setState(() {
              final on = _materialize(all);
              if (v ?? false) {
                on.add(_dayKey(d));
              } else {
                on.remove(_dayKey(d));
              }
            }),
          ),
      ],
    );
  }

  Future<void> _sharePdf(BuildContext context, String text) =>
      _outputPdf(context, text, download: false);

  /// 存到「下載」資料夾（分享選單存不了檔的 app 用）
  Future<void> _downloadPdf(BuildContext context, String text) =>
      _outputPdf(context, text, download: true);

  Future<void> _outputPdf(
    BuildContext context,
    String text, {
    required bool download,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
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
      final name = '${pdfFileName(title)}.pdf';
      if (download) {
        await ref.read(fileSaverProvider)(
          name,
          bytes,
          mimeType: 'application/pdf',
        );
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.aiProvideDownloaded(name))),
        );
      } else {
        await sharer.shareBytes(
          bytes,
          fileName: name,
          mimeType: 'application/pdf',
        );
      }
    } catch (e) {
      recordError(e);
      messenger.showSnackBar(SnackBar(content: Text(l10n.exportPdfFailed(e))));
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
        title: Text(
          index == null
              ? AppLocalizations.of(context).tripExportAll
              : AppLocalizations.of(context).dayExport,
        ),
        actions: [
          TextButton(
            key: const Key('export-reset'),
            onPressed: notifier.reset,
            child: Text(AppLocalizations.of(context).exportRestoreDefaults),
          ),
        ],
      ),
      body: text == null
          ? Center(child: Text(AppLocalizations.of(context).dayGone))
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                _dayPicker(context),
                toggle(
                  'times',
                  AppLocalizations.of(context).exportTime,
                  options.includeTimes,
                  (v) => options.copyWith(includeTimes: v),
                ),
                toggle(
                  'alternatives',
                  AppLocalizations.of(context).exportBackupFlights,
                  options.includeAlternatives,
                  (v) => options.copyWith(includeAlternatives: v),
                ),
                toggle(
                  'sections',
                  AppLocalizations.of(context).exportOtherBlocks,
                  options.includeSections,
                  (v) => options.copyWith(includeSections: v),
                  subtitle: AppLocalizations.of(context).exportOtherBlocksHelp,
                ),
                toggle(
                  'codes',
                  AppLocalizations.of(context).exportConfirmCodes,
                  options.includeBookingCodes,
                  (v) => options.copyWith(includeBookingCodes: v),
                ),
                toggle(
                  'expenses',
                  AppLocalizations.of(context).exportExpenses,
                  options.includeExpenses,
                  (v) => options.copyWith(includeExpenses: v),
                ),
                toggle(
                  'shopping',
                  AppLocalizations.of(context).navShopping,
                  options.includeShopping,
                  (v) => options.copyWith(includeShopping: v),
                  subtitle: index == null
                      ? AppLocalizations.of(context).exportAllItemsAtEnd
                      : AppLocalizations.of(context).exportItemsPlannedToday,
                ),
                if (options.includeShopping)
                  toggle(
                    'shopping-prices',
                    AppLocalizations.of(context).exportShoppingAmounts,
                    options.includeShoppingPrices,
                    (v) => options.copyWith(includeShoppingPrices: v),
                  ),
                toggle(
                  'place-details',
                  AppLocalizations.of(context).exportPlaceAddress,
                  options.placeStyle == PlaceExportStyle.withDetails,
                  (v) => options.copyWith(
                    placeStyle: v
                        ? PlaceExportStyle.withDetails
                        : PlaceExportStyle.nameOnly,
                  ),
                ),
                toggle(
                  'all-plans',
                  AppLocalizations.of(context).exportAllPlans,
                  options.planMode == PlanExportMode.all,
                  (v) => options.copyWith(
                    planMode: v
                        ? PlanExportMode.all
                        : PlanExportMode.adoptedOnly,
                  ),
                  subtitle: AppLocalizations.of(context).exportAllPlansHelp,
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: text.isEmpty
                      ? Text(
                          AppLocalizations.of(context).exportPickOneDay,
                          key: Key('export-none'),
                        )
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
                        label: Text(AppLocalizations.of(context).commonCopy),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final l10n = AppLocalizations.of(context);
                          await Clipboard.setData(ClipboardData(text: text));
                          messenger.showSnackBar(
                            SnackBar(content: Text(l10n.commonCopied)),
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
                    IconButton(
                      key: const Key('export-pdf-download'),
                      tooltip: AppLocalizations.of(context).exportPdfDownload,
                      icon: const Icon(Icons.download),
                      onPressed: () => _downloadPdf(context, text),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('export-share'),
                        icon: const Icon(Icons.share),
                        label: Text(AppLocalizations.of(context).viewerShare),
                        onPressed: () => ref
                            .read(noteSharerProvider)
                            .shareText(
                              text,
                              title: AppLocalizations.of(
                                context,
                              ).exportShareSubject,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

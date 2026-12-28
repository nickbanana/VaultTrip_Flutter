import 'package:path/path.dart' as p;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/day_plan_selection_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/pick_one.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/postpone.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/reschedule_files.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, reloadStale, reportEditError;
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show CalendarDay;
import 'package:vault_trip/widgets/itinerary/move_day_sheet.dart';
import 'package:vault_trip/widgets/itinerary/pick_one_sheet.dart';
import 'package:vault_trip/widgets/itinerary/postpone_sheet.dart';
import 'package:vault_trip/widgets/itinerary/wishlist_return_sheet.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

/// 現在時間；測試用固定的取代
final postponeClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// 行程項目的改期操作：移到別天、退回待選、順延、就選這天。
class RescheduleActions {
  final WidgetRef ref;
  final ItineraryNote note;
  final String section;
  final List<Map<String, dynamic>> items;
  final int index;
  final VaultSchema schema;

  const RescheduleActions({
    required this.ref,
    required this.note,
    required this.section,
    required this.items,
    required this.index,
    required this.schema,
  });

  bool _sameItem(DayBody body, int blockIndex, List<String> lines) =>
      blockIndex < body.blocks.length &&
      body.blocks[blockIndex].isItem &&
      listEquals(body.blocks[blockIndex].lines, lines);

  bool _isCurrent(CalendarDay d) =>
      d.note.filePath == note.filePath &&
      d.section == section &&
      d.index == index;

  List<PickOneMatch> _pickOneMatches(
    DayBody body,
    int blockIndex,
    VaultLinkIndex linkIndex,
  ) => findPickOne(
    notes: ref.read(parsedNotesProvider).value?.notes ?? const [],
    schema: schema,
    linkIndex: linkIndex,
    body: body,
    index: blockIndex,
    sourcePath: note.filePath,
    isCurrent: _isCurrent,
  );

  /// 這一項可不可以「就選這天」：寫了「擇一」，而且別天有同一項。
  /// 連結索引還沒讀好時先當作可以，按下去再確認
  bool canPickOne(DayBody body, int blockIndex) {
    if (!isPickOne(body, blockIndex)) return false;
    final linkIndex = ref.read(wikiLinkIndexProvider).value;
    return linkIndex == null ||
        _pickOneMatches(body, blockIndex, linkIndex).isNotEmpty;
  }

  /// 留下第 [blockIndex] 個項目，把別天寫了「擇一」的同一項拿掉（先備份）。
  Future<void> pickOne(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final linkIndex = await ref.read(wikiLinkIndexProvider.future);
      final contents = <String, String>{};

      /// 在最新的檔案內容裡找到某一天的某一項；和畫面上的不同回傳 null
      Future<({UnitRef unit, DayBody body, UnitSummary summary})?> locate({
        required String path,
        required String section,
        required List<Map<String, dynamic>> items,
        required int index,
        required int blockIndex,
        required List<String> lines,
      }) async {
        final content = contents[path] ??= await storage.readString(path);
        final day = locateDayAt(
          content: content,
          schema: schema,
          section: section,
          items: items,
          index: index,
        );
        if (day == null) return null;
        final body = DayBody.parse(
          dayBodyOf(resolveDay(content, schema, day)!),
        );
        if (!_sameItem(body, blockIndex, lines)) return null;
        final unit = UnitRef(
          day: day,
          index: blockIndex,
          date: DayItemView(schema.dayItem, items[index]).date,
        );
        return (
          unit: unit,
          body: body,
          summary: summarizeUnit(
            content: content,
            schema: schema,
            source: unit,
          ),
        );
      }

      final keep = await locate(
        path: note.filePath,
        section: section,
        items: items,
        index: index,
        blockIndex: blockIndex,
        lines: lines,
      );
      if (keep == null) {
        await reloadStale(ref, messenger);
        return;
      }
      final others = <({CalendarDay day, UnitRef unit, UnitSummary summary})>[];
      for (final match in _pickOneMatches(keep.body, blockIndex, linkIndex)) {
        final day = match.day;
        final found = await locate(
          path: day.note.filePath,
          section: day.section!,
          items: day.items!,
          index: day.index!,
          blockIndex: match.index,
          lines: match.lines,
        );
        if (found == null) {
          await reloadStale(ref, messenger);
          return;
        }
        others.add((day: day, unit: found.unit, summary: found.summary));
      }
      if (others.isEmpty) {
        messenger.showMessage(l10n.pickOneNoMatch(pickOneMark));
        return;
      }
      if (!context.mounted) return;
      final picked = await showPickOneSheet(
        context,
        keep: keep.summary,
        date: keep.unit.date,
        rows: [
          for (final o in others)
            (date: o.day.date, noteTitle: o.day.note.title, summary: o.summary),
        ],
      );
      if (picked == null || picked.isEmpty) return;

      final chosen = [
        for (final (i, o) in others.indexed)
          if (picked.contains(i)) o,
      ];
      final drops = <String, List<UnitRef>>{};
      for (final o in chosen) {
        drops.putIfAbsent(o.day.note.filePath, () => []).add(o.unit);
      }
      String days(bool Function(String path) where) => {
        for (final o in chosen)
          if (where(o.day.note.filePath))
            '${o.day.date.month}/${o.day.date.day}',
      }.join('、');
      try {
        await dropUnits(
          storage: storage,
          schema: schema,
          keepPath: note.filePath,
          keep: keep.unit.day,
          drops: drops,
        );
      } on PartlyDroppedException catch (e) {
        await reloadParsedNotes(ref);
        messenger.showMessage(
          l10n.pickOnePartly(
            days(e.done.contains),
            days((p) => !e.done.contains(p)),
          ),
        );
        return;
      }
      await reloadParsedNotes(ref);
      final unmatched = chosen.any((o) => o.summary.unmatchedDeparture);
      final suffix = unmatched ? l10n.rescheduleLeaveKept : '';
      messenger.showMessage(l10n.pickOneRemoved(days((_) => true), suffix));
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.wishPickDayFailed);
    }
  }

  /// 把第 [blockIndex] 個項目（連同說明、備案、花費、出門提醒）移到別天。
  Future<void> moveToDay(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final content = await storage.readString(note.filePath);
      final day = locateDayAt(
        content: content,
        schema: schema,
        section: section,
        items: items,
        index: index,
      );
      if (day == null) {
        await reloadStale(ref, messenger);
        return;
      }
      final block = resolveDay(content, schema, day)!;
      final body = DayBody.parse(dayBodyOf(block));
      if (!_sameItem(body, blockIndex, lines)) {
        await reloadStale(ref, messenger);
        return;
      }
      final date = DayItemView(schema.dayItem, items[index]).date;
      final source = UnitRef(day: day, index: blockIndex, date: date);
      final summary = summarizeUnit(
        content: content,
        schema: schema,
        source: source,
      );
      if (!context.mounted) return;
      final pick = await showMoveDaySheet(
        context,
        summary: summary,
        date: date,
        isCurrent: _isCurrent,
      );
      if (pick == null) return;

      final targetPath = pick.day.note.filePath;
      final targetContent = targetPath == note.filePath
          ? content
          : await storage.readString(targetPath);
      final targetDay = locateDayAt(
        content: targetContent,
        schema: schema,
        section: pick.day.section!,
        items: pick.day.items!,
        index: pick.day.index!,
      );
      if (targetDay == null) {
        await reloadStale(ref, messenger);
        return;
      }

      final toLabel = '${pick.day.date.month}/${pick.day.date.day}';
      final fromLabel = date == null
          ? l10n.rescheduleOriginalDay
          : '${date.month}/${date.day}';
      try {
        await moveUnitToDay(
          storage: storage,
          schema: schema,
          sourcePath: note.filePath,
          source: source,
          targetPath: targetPath,
          target: targetDay,
          targetDate: pick.day.date,
          keepTime: pick.keepTime,
        );
      } on SourceNotRemovedException {
        await reloadParsedNotes(ref);
        messenger.showMessage(l10n.movedCopyKept(toLabel, fromLabel));
        return;
      }
      await reloadParsedNotes(ref);
      final suffix = summary.unmatchedDeparture
          ? l10n.rescheduleLeaveNotMoved
          : '';
      messenger.showMessage(l10n.movedTo(toLabel, suffix));
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.moveDayFailed);
    }
  }

  /// 把第 [blockIndex] 個項目退回待選行程（既有檔案或建立新檔案），並從當天刪除。
  Future<void> returnToWishlist(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final content = await storage.readString(note.filePath);
      final day = locateDayAt(
        content: content,
        schema: schema,
        section: section,
        items: items,
        index: index,
      );
      if (day == null) {
        await reloadStale(ref, messenger);
        return;
      }
      final block = resolveDay(content, schema, day)!;
      final body = DayBody.parse(dayBodyOf(block));
      if (!_sameItem(body, blockIndex, lines)) {
        await reloadStale(ref, messenger);
        return;
      }
      final date = DayItemView(schema.dayItem, items[index]).date;
      final source = UnitRef(day: day, index: blockIndex, date: date);
      final summary = summarizeUnit(
        content: content,
        schema: schema,
        source: source,
      );
      final unitLines = body.unitLines(blockIndex);
      final headBody = body.blocks[blockIndex].body;
      final stem = returnFileStem(headBody);

      if (!context.mounted) return;
      final choice = await showWishlistReturnSheet(
        context,
        summary: summary,
        date: date,
        body: body,
        blockIndex: blockIndex,
        unitLines: unitLines,
        sourcePath: note.filePath,
        stem: stem,
      );
      if (choice == null) return;

      final hasPlace = _hasPlaceLink(headBody);
      final newContent = newWishlistContent(
        unitLines: unitLines,
        time: summary.time,
        date: date,
        hasPlace: hasPlace,
      );
      final fromLabel = date == null
          ? l10n.rescheduleOriginalDay
          : '${date.month}/${date.day}';
      final String returnedPath;
      try {
        returnedPath = await returnUnitToWishlist(
          storage: storage,
          schema: schema,
          sourcePath: note.filePath,
          source: source,
          existingPath: choice.existingPath,
          details: choice.details,
          folder: choice.folder,
          stem: stem,
          newContent: newContent,
        );
      } on SourceNotRemovedException {
        await reloadParsedNotes(ref);
        final targetName = choice.existingPath == null
            ? stem
            : p.basenameWithoutExtension(choice.existingPath!);
        messenger.showMessage(l10n.wishCopyKept(targetName, fromLabel));
        return;
      }
      await reloadParsedNotes(ref);
      final suffix = summary.unmatchedDeparture
          ? l10n.rescheduleLeaveNotMoved
          : '';
      messenger.showMessage(
        '${l10n.returnedToWishlist(p.basenameWithoutExtension(returnedPath))}$suffix',
      );
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.returnToWishlistFailed);
    }
  }

  /// 把這一天後面的項目往後延：[from] 是從哪一項開始；沒給的話，今天列還沒開始的，
  /// 其他天全部列出。只改一個檔案裡的時間，不備份。
  Future<void> postpone(
    BuildContext context, {
    ({int index, List<String> lines})? from,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final content = await storage.readString(note.filePath);
      final day = locateDayAt(
        content: content,
        schema: schema,
        section: section,
        items: items,
        index: index,
      );
      if (day == null) {
        await reloadStale(ref, messenger);
        return;
      }
      final text = dayBodyOf(resolveDay(content, schema, day)!);
      final body = DayBody.parse(text);
      if (from != null && !_sameItem(body, from.index, from.lines)) {
        await reloadStale(ref, messenger);
        return;
      }
      final date = DayItemView(schema.dayItem, items[index]).date;
      final now = ref.read(postponeClockProvider)();
      final isToday = date != null && DateUtils.isSameDay(date, now);
      final plans = body.plansOf();
      final selected = plans == null
          ? null
          : selectedDayPlan(
              plans,
              ref.read(dayPlanSelectionProvider),
              '${note.filePath}|$section|$index',
            );
      final list = postponeDay(
        body,
        plan: selected?.plan,
        sub: selected?.sub,
        from: from?.index,
        notBefore: from == null && isToday ? now.hour * 60 + now.minute : null,
      );
      if (list.items.isEmpty) {
        messenger.showMessage(
          isToday ? l10n.postponeNoUpcoming : l10n.postponeNoTimed,
        );
        return;
      }
      if (!context.mounted) return;
      final choice = await showPostponeSheet(
        context,
        day: list,
        dateLabel: date == null
            ? AppLocalizations.of(context).thisDay
            : shortDateWithWeekday(AppLocalizations.of(context), date),
      );
      if (choice == null) return;

      var unmatched = false;
      await editTextFile(
        storage: storage,
        path: note.filePath,
        transform: (latest) {
          final result = postponeInFile(
            content: latest,
            schema: schema,
            day: day,
            date: date,
            expectedBody: text,
            picked: choice.picked,
            minutes: choice.minutes,
          );
          unmatched = result.unmatchedDeparture;
          return result.content;
        },
      );
      await reloadParsedNotes(ref);
      final suffix = unmatched ? l10n.rescheduleLeaveNotChanged : '';
      messenger.showMessage(
        l10n.postponed(choice.picked.length, choice.minutes, suffix),
      );
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.postponeFailed);
    }
  }

  bool _hasPlaceLink(String headBody) {
    final notes = ref.read(parsedNotesProvider).value?.notes;
    final linkIndex = ref.read(wikiLinkIndexProvider).value;
    if (notes == null || linkIndex == null) {
      return splitTitleAndPlace(headBody).place != null;
    }
    final places = collectPlaceCandidates(
      notes: notes,
      schema: schema,
      index: linkIndex,
    );
    for (final m in wikilinkPattern.allMatches(headBody)) {
      if (findPlaceCandidate(m.group(1)!, places, linkIndex) != null) {
        return true;
      }
    }
    return false;
  }
}

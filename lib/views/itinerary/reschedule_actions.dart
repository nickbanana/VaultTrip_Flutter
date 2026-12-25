import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/storage/reschedule_files.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/views/itinerary/edit_day_screen.dart'
    show dayNotEditableMessage;
import 'package:vault_trip/widgets/itinerary/move_day_sheet.dart';
import 'package:vault_trip/widgets/itinerary/wishlist_return_sheet.dart';

/// 行程項目的改期操作：移到別天、退回待選。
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

  void _show(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 把第 [blockIndex] 個項目（連同說明、備案、花費、出門提醒）移到別天。
  Future<void> moveToDay(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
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
        _show(messenger, dayNotEditableMessage);
        return;
      }
      final block = resolveDay(content, schema, day)!;
      final body = DayBody.parse(dayBodyOf(block));
      if (!_sameItem(body, blockIndex, lines)) {
        _show(messenger, dayNotEditableMessage);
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
        isCurrent: (d) =>
            d.note.filePath == note.filePath &&
            d.section == section &&
            d.index == index,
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
        _show(messenger, dayNotEditableMessage);
        return;
      }

      final toLabel = '${pick.day.date.month}/${pick.day.date.day}';
      final fromLabel = date == null ? '原本那天' : '${date.month}/${date.day}';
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
        _show(messenger, '已加進 $toLabel，但 $fromLabel 的那一份沒拿掉，現在兩天都有');
        return;
      }
      await reloadParsedNotes(ref);
      final suffix = summary.unmatchedDeparture ? '，出門提醒沒有跟著改，請自己確認' : '';
      _show(messenger, '已移到 $toLabel$suffix');
    } catch (e) {
      showDayEditError(messenger, e, '移到別天失敗');
    }
  }

  /// 把第 [blockIndex] 個項目退回待選行程（既有檔案或建立新檔案），並從當天刪除。
  Future<void> returnToWishlist(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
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
        _show(messenger, dayNotEditableMessage);
        return;
      }
      final block = resolveDay(content, schema, day)!;
      final body = DayBody.parse(dayBodyOf(block));
      if (!_sameItem(body, blockIndex, lines)) {
        _show(messenger, dayNotEditableMessage);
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
      final fromLabel = date == null ? '原本那天' : '${date.month}/${date.day}';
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
            : _fileTitle(choice.existingPath!);
        _show(messenger, '已加進 $targetName，但 $fromLabel 的那一份沒拿掉，現在兩邊都有');
        return;
      }
      await reloadParsedNotes(ref);
      final suffix = summary.unmatchedDeparture ? '，出門提醒沒有跟著改，請自己確認' : '';
      _show(messenger, '已退回待選：${_fileTitle(returnedPath)}$suffix');
    } catch (e) {
      showDayEditError(messenger, e, '退回待選失敗');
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
    for (final m in RegExp(r'\[\[([^\[\]]+)\]\]').allMatches(headBody)) {
      if (findPlaceCandidate(m.group(1)!, places, linkIndex) != null) {
        return true;
      }
    }
    return false;
  }

  String _fileTitle(String path) {
    final base = path.split('/').last;
    return base.toLowerCase().endsWith('.md')
        ? base.substring(0, base.length - 3)
        : base;
  }
}

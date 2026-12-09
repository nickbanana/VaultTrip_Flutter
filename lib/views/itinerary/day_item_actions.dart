import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart'
    show dayNotEditableMessage;
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/item_edit_sheet.dart';

/// 重新載入解析結果；寫入已經成功，失敗只記錄（行程頁可以下拉重整）
Future<void> reloadParsedNotes(WidgetRef ref) async {
  try {
    await ref.read(parsedNotesProvider.notifier).updateNotes();
  } catch (e) {
    debugPrint('重新載入筆記失敗: $e');
  }
}

/// 把編輯單日時的例外轉成給使用者看的說明
void showDayEditError(
  ScaffoldMessengerState messenger,
  Object error,
  String what,
) {
  final message = switch (error) {
    DayExistsException() ||
    DayHeaderUnsupportedException() ||
    DaySectionNotFoundException() => error.toString(),
    DayNotFoundException() => dayNotEditableMessage,
    VaultEditConflict() => '檔案剛被修改，請再試一次',
    _ => '$what：$error',
  };
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// 對某一份行程筆記裡的某一天做項目層級的編輯（點項目編輯、點空白新增、拖曳換時間、
/// 調整時長）。行程頁與月曆模式的日卡共用：兩邊都是在最新的檔案內容裡重新定位那一天、
/// 確認內容沒被改過，才只改那一天寫回。
class DayItemActions {
  final WidgetRef ref;
  final ItineraryNote note;

  /// 這一天所在的區塊（H2）標題，與該區塊的單日項目、這一天在其中的位置
  final String section;
  final List<Map<String, dynamic>> items;
  final int index;
  final VaultSchema schema;

  const DayItemActions({
    required this.ref,
    required this.note,
    required this.section,
    required this.items,
    required this.index,
    required this.schema,
  });

  /// 單日內容，並接上編輯、新增、拖曳、調整時長；[hourHeight] 是時間軸每小時的高度
  Widget buildContent(
    BuildContext context,
    String content, {
    double hourHeight = defaultTimelineHourHeight,
  }) => DayContent(
    content: content,
    sourcePath: note.filePath,
    hourHeight: hourHeight,
    onEditItem: (blockIndex, lines) => editItem(context, blockIndex, lines),
    onMoveItem: (blockIndex, lines, startMinutes) => retimeItem(
      context,
      blockIndex,
      lines,
      (time) => movedRange(time, startMinutes),
    ),
    onResizeItem: (blockIndex, lines, endMinutes) => retimeItem(
      context,
      blockIndex,
      lines,
      (time) => resizedRange(time, endMinutes),
    ),
    onAddItem: (startMinutes) => addItem(context, startMinutes),
  );

  /// 在最新的檔案內容裡找到這一天，連同它標題之後的內容；
  /// 找不到（檔案已被改過）時顯示說明並回傳 null
  Future<({VaultStorage storage, DayRef day, DayBody body})?> _loadDay(
    ScaffoldMessengerState messenger,
  ) async {
    final storage = await ref.read(vaultStorageProvider.future);
    final content = await storage.readString(note.filePath);
    final data = items[index];
    final day = locateDay(
      content: content,
      schema: schema,
      section: section,
      data: data,
      occurrence: items.take(index).where((d) => mapEquals(d, data)).length,
    );
    if (day == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(dayNotEditableMessage)));
      return null;
    }
    final body = DayBody.parse(dayBodyOf(resolveDay(content, schema, day)!));
    return (storage: storage, day: day, body: body);
  }

  /// 檔案裡 [blockIndex] 的項目要和畫面上點的是同一行，否則內容已經變了
  bool _sameItem(DayBody body, int blockIndex, List<String> lines) =>
      blockIndex < body.blocks.length &&
      body.blocks[blockIndex].isItem &&
      listEquals(body.blocks[blockIndex].lines, lines);

  void _changed(ScaffoldMessengerState messenger) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(dayNotEditableMessage)));

  /// 開編輯面板改 [blockIndex] 的項目，完成後只改這一天的內容寫回
  Future<void> _saveFromSheet(
    BuildContext context,
    ({VaultStorage storage, DayRef day, DayBody body}) loaded,
    DayBody body,
    int blockIndex,
  ) async {
    final edited = await showItemEditSheet(
      context,
      body: body,
      index: blockIndex,
      entryTime: schema.dayItem.entryTime,
      original: loaded.body,
    );
    if (edited == null) return;
    await editDayBody(
      storage: loaded.storage,
      path: note.filePath,
      schema: schema,
      ref: loaded.day,
      body: edited.toText(),
    );
    await reloadParsedNotes(ref);
  }

  /// 點時間軸（含全日區）上的項目：在最新的檔案內容裡找到那一行，開編輯面板，
  /// 完成後只改那一行寫回
  Future<void> editItem(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null) return;
      if (!_sameItem(loaded.body, blockIndex, lines)) {
        _changed(messenger);
        return;
      }
      if (!context.mounted) return;
      await _saveFromSheet(context, loaded, loaded.body, blockIndex);
    } catch (e) {
      showDayEditError(messenger, e, '儲存失敗');
    }
  }

  /// 拖曳時間軸上的項目換時間或調整時長：確認檔案裡那一行沒有被改過，
  /// 只把行首時間換成 [change] 算出的新時間寫回，其餘字元不動
  Future<void> retimeItem(
    BuildContext context,
    int blockIndex,
    List<String> lines,
    TimeRange? Function(TimeRange time) change,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null) return;
      final body = loaded.body;
      if (!_sameItem(body, blockIndex, lines)) {
        _changed(messenger);
        return;
      }
      final time = body.blocks[blockIndex].time;
      final moved = time == null ? null : change(time);
      if (moved == null || moved == time) return;
      final edited = body.setTime(
        blockIndex,
        moved,
        entryTime: schema.dayItem.entryTime,
      );
      await editDayBody(
        storage: loaded.storage,
        path: note.filePath,
        schema: schema,
        ref: loaded.day,
        body: edited.toText(),
      );
      await reloadParsedNotes(ref);
    } catch (e) {
      showDayEditError(messenger, e, '儲存失敗');
    }
  }

  /// 點時間軸的空白處：在這一天的最後新增一個從 [startMinutes] 開始的項目，
  /// 開編輯面板輸入內容；按完成才寫入，取消就什麼都不改
  Future<void> addItem(BuildContext context, int startMinutes) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null || !context.mounted) return;
      var body = loaded.body;
      final at = body.insertedIndex(body.lastUnitStart);
      body = body.insertItemAfter(body.lastUnitStart, '');
      body = body.setTime(
        at,
        TimeRange(ClockTime(startMinutes)),
        entryTime: schema.dayItem.entryTime,
      );
      await _saveFromSheet(context, loaded, body, at);
    } catch (e) {
      showDayEditError(messenger, e, '儲存失敗');
    }
  }
}

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/reschedule_files.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/services/schema/shopping_list.dart'
    show ShoppingChangedException;
import 'package:vault_trip/services/schema/time_tidy.dart'
    show TimeTidyChangedException;
import 'package:vault_trip/services/schema/todo_list.dart'
    show TodoChangedException;
import 'package:vault_trip/services/storage/schema_migration_files.dart'
    show SchemaMigrationChangedException;
import 'package:vault_trip/views/itinerary/edit_day_screen.dart'
    show dayNotEditableMessage, sectionNotEditableMessage;
import 'package:vault_trip/views/itinerary/edit_item_screen.dart';
import 'package:vault_trip/views/itinerary/reschedule_actions.dart';
import 'package:vault_trip/views/itinerary/todo_actions.dart';
import 'package:vault_trip/widgets/itinerary/day_plans_view.dart';
import 'package:vault_trip/widgets/itinerary/expense_dialog.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/departure_lead_sheet.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 寫入成功後重新載入解析結果
Future<void> reloadParsedNotes(WidgetRef ref) =>
    ref.read(parsedNotesProvider.notifier).updateAfterWrite();

/// 把編輯單日時的例外轉成給使用者看的說明
void showDayEditError(
  ScaffoldMessengerState messenger,
  Object error,
  String what,
) {
  recordError(error, what: what);
  final message = switch (error) {
    DayExistsException() ||
    DayHeaderUnsupportedException() ||
    DaySectionNotFoundException() ||
    SourceNotRemovedException() ||
    WishlistFileMissingException() ||
    TodoChangedException() ||
    ShoppingChangedException() ||
    SchemaMigrationChangedException() ||
    TimeTidyChangedException() => error.toString(),
    DayNotFoundException() => dayNotEditableMessage,
    SectionNotFoundException() => sectionNotEditableMessage,
    VaultEditConflict() => activeL10n.errFileJustChanged,
    _ => activeL10n.errWithReason(what, '$error'),
  };
  messenger.showMessage(message);
}

/// 畫面上的內容和檔案對不上（檔案在別處改過）時的說明
String get staleReloadedMessage => activeL10n.errStaleReloaded;

/// 畫面上的內容和檔案對不上：重新載入再說明，讓使用者直接在同一頁再試一次
Future<void> reloadStale(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  Object error = const StaleContentException(),
  String? what,
}) async {
  recordError(error, what: what);
  if (ref.context.mounted) await reloadParsedNotes(ref);
  messenger.showMessage(staleReloadedMessage);
}

/// [showDayEditError]，但檔案在別處改過時先重新載入（[reloadStale]）。
/// 編輯頁不用這個：打到一半的內容還在畫面上，重新載入也不能直接再存。
Future<void> reportEditError(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  Object error,
  String what,
) async {
  switch (error) {
    case DayNotFoundException() ||
        SectionNotFoundException() ||
        TodoChangedException() ||
        ShoppingChangedException() ||
        VaultEditConflict():
      await reloadStale(ref, messenger, error: error, what: what);
    default:
      showDayEditError(messenger, error, what);
  }
}

/// 從最新的檔案內容讀出的一天
typedef _LoadedDay = ({
  VaultStorage storage,
  DayRef day,
  DayBody body,
  String title,
});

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

  RescheduleActions get _reschedule => RescheduleActions(
    ref: ref,
    note: note,
    section: section,
    items: items,
    index: index,
    schema: schema,
  );

  /// 單日內容，並接上編輯、新增、拖曳、調整時長；[hourHeight] 是時間軸每小時的高度
  Widget buildContent(
    BuildContext context,
    String content, {
    double hourHeight = defaultTimelineHourHeight,
    DayViewMode? view,
    TimelineMapLink? mapLink,
  }) => DayContent(
    view: view,
    mapLink: mapLink,
    content: content,
    sourcePath: note.filePath,
    hourHeight: hourHeight,
    onEditItem: (blockIndex, lines) => editItem(context, blockIndex, lines),
    onAddTodo: (blockIndex, lines) =>
        addTodoFromItem(context, blockIndex, lines),
    onAddDeparture: (blockIndex, lines) =>
        addDepartureFromItem(context, blockIndex, lines),
    onMoveToDay: (blockIndex, lines) =>
        _reschedule.moveToDay(context, blockIndex, lines),
    onReturnToWishlist: (blockIndex, lines) =>
        _reschedule.returnToWishlist(context, blockIndex, lines),
    onPostpone: (blockIndex, lines) =>
        _reschedule.postpone(context, from: (index: blockIndex, lines: lines)),
    pickOneOf: (blockIndex, lines) =>
        _reschedule.canPickOne(DayBody.parse(content), blockIndex)
        ? () => _reschedule.pickOne(context, blockIndex, lines)
        : null,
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
    onUseAlternative: (blockIndex, unitMarkdown, offset) =>
        useAlternative(context, blockIndex, unitMarkdown, offset),
  );

  /// 有兩個以上方案的一天：方案切換與採用（不畫時間軸）
  Widget buildPlans(
    BuildContext context,
    DayBody body,
    DayPlans plans, {
    double hourHeight = defaultTimelineHourHeight,
    DayViewMode? view,
    TimelineMapLink Function(PlanView view)? mapLinkOf,
  }) => DayPlansView(
    contentBuilder: (plan) => _planContent(
      context,
      body,
      plan,
      hourHeight,
      view,
      mapLinkOf?.call(plan),
    ),
    body: body,
    plans: plans,
    dayKey: '${note.filePath}|$section|$index',
    sourcePath: note.filePath,
    onAdopt: (blockIndex, lines, adopt) =>
        adoptPlan(context, blockIndex, lines, adopt),
  );

  /// 方案檢視的時間軸：回呼裡的 block index 與原文行換回檔案裡原本的（檢視拿掉了方案那一層縮排）
  Widget _planContent(
    BuildContext context,
    DayBody original,
    PlanView view,
    double hourHeight,
    DayViewMode? mode,
    TimelineMapLink? mapLink,
  ) {
    int at(int i) => view.origin[i];
    List<String> lines(int i) => original.blocks[at(i)].lines;
    return DayContent(
      view: mode,
      mapLink: mapLink,
      content: view.body.toText(),
      body: view.body,
      sourcePath: note.filePath,
      hourHeight: hourHeight,
      onEditItem: (i, _) => editItem(context, at(i), lines(i)),
      onAddTodo: (i, _) => addTodoFromItem(context, at(i), lines(i)),
      onAddDeparture: (i, _) => addDepartureFromItem(context, at(i), lines(i)),
      onMoveToDay: (i, _) => _reschedule.moveToDay(context, at(i), lines(i)),
      onReturnToWishlist: (i, _) =>
          _reschedule.returnToWishlist(context, at(i), lines(i)),
      onPostpone: (i, _) =>
          _reschedule.postpone(context, from: (index: at(i), lines: lines(i))),
      pickOneOf: (i, _) => _reschedule.canPickOne(original, at(i))
          ? () => _reschedule.pickOne(context, at(i), lines(i))
          : null,
      onMoveItem: (i, _, start) => retimeItem(
        context,
        at(i),
        lines(i),
        (time) => movedRange(time, start),
      ),
      onResizeItem: (i, _, end) => retimeItem(
        context,
        at(i),
        lines(i),
        (time) => resizedRange(time, end),
      ),
      onAddItem: (start) => addItem(context, start),
      onUseAlternative: (i, _, offset) => useAlternative(
        context,
        at(i),
        unitMarkdownOf(original, at(i)),
        offset,
      ),
    );
  }

  /// 在最新的檔案內容裡找到這一天，連同它標題之後的內容；
  /// 找不到（檔案已被改過）時顯示說明並回傳 null
  Future<_LoadedDay?> _loadDay(ScaffoldMessengerState messenger) async {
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
      return null;
    }
    final block = resolveDay(content, schema, day)!;
    final body = DayBody.parse(dayBodyOf(block));
    return (
      storage: storage,
      day: day,
      body: body,
      title: block.raw.split('\n').first.trim(),
    );
  }

  /// [_loadDay]，再確認檔案裡 [blockIndex] 的項目和畫面上點的是同一行；
  /// 內容已經變了就顯示說明並回傳 null
  Future<_LoadedDay?> _loadItem(
    ScaffoldMessengerState messenger,
    int blockIndex,
    List<String> lines,
  ) async {
    final loaded = await _loadDay(messenger);
    if (loaded == null) return null;
    final blocks = loaded.body.blocks;
    if (blockIndex < blocks.length &&
        blocks[blockIndex].isItem &&
        listEquals(blocks[blockIndex].lines, lines)) {
      return loaded;
    }
    await reloadStale(ref, messenger);
    return null;
  }

  /// 把 [edited] 寫回這一天並重新載入
  Future<void> _save(_LoadedDay loaded, DayBody edited) async {
    await editDayBody(
      storage: loaded.storage,
      path: note.filePath,
      schema: schema,
      ref: loaded.day,
      body: edited.toText(),
    );
    await reloadParsedNotes(ref);
  }

  /// 開單項目編輯頁（景點、標題、時間、說明）。[index] 是要編輯的項目的 block 位置；
  /// [newItemStartMinutes] 是新增一個從這個時間開始的項目。儲存由編輯頁自己做，
  /// 成功後它會重新載入筆記。
  Future<void> _openEditor(
    BuildContext context,
    _LoadedDay loaded, {
    int? index,
    int? newItemStartMinutes,
  }) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditItemScreen(
          filePath: note.filePath,
          title: loaded.title,
          day: loaded.day,
          initialBody: loaded.body.toText(),
          index: index,
          newItemStartMinutes: newItemStartMinutes,
          onAddTodo: addTodoForDraft,
        ),
      ),
    );
  }

  /// 點時間軸（含全日區）上的項目：在最新的檔案內容裡確認那一行還在，
  /// 開單項目編輯頁
  Future<void> editItem(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadItem(messenger, blockIndex, lines);
      if (loaded == null) return;
      if (!context.mounted) return;
      await _openEditor(context, loaded, index: blockIndex);
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.saveFailed);
    }
  }

  /// 從行程項目新增待辦：開待辦面板，內容預填成項目的標題（有景點連結就一起帶），
  /// 截止日預填成這一天；按完成才寫進待辦區塊，取消什麼都不改。
  Future<void> addTodoForDraft(BuildContext context, ItemDraft draft) {
    final date = DayItemView(schema.dayItem, items[index]).date;
    return TodoActions(
      ref: ref,
      note: note,
      schema: schema,
    ).add(context, initialDate: date, text: draft.bodyText, due: date);
  }

  /// 檢視 modal 上的「新增待辦」：確認那一行還在，用項目的內容開待辦面板
  Future<void> addTodoFromItem(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadItem(messenger, blockIndex, lines);
      if (loaded == null) return;
      if (!context.mounted) return;
      await addTodoForDraft(context, draftFromItem(loaded.body, blockIndex));
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.todoAddFailed);
    }
  }

  /// 檢視 modal 上的「出門提醒」：問提前多久，加一筆「出門：項目 #出門」待辦，
  /// 提醒設在項目開始時間往前推，截止日是這一天。項目要有開始時間、這一天要有日期。
  Future<void> addDepartureFromItem(
    BuildContext context,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadItem(messenger, blockIndex, lines);
      if (loaded == null) return;
      final time = loaded.body.blocks[blockIndex].time;
      final date = DayItemView(schema.dayItem, items[index]).date;
      if (time == null || date == null) {
        messenger.showMessage(l10n.leaveReminderNeedsTime);
        return;
      }
      if (!context.mounted) return;
      final lead = await showDepartureLeadSheet(context);
      if (lead == null) return;
      final start = DateTime(
        date.year,
        date.month,
        date.day,
        time.start.minutes ~/ 60,
        time.start.minutes % 60,
      );
      final title = draftFromItem(loaded.body, blockIndex).bodyText;
      if (!context.mounted) return;
      await TodoActions(ref: ref, note: note, schema: schema).addDeparture(
        context,
        title: title,
        due: date,
        reminder: start.subtract(Duration(minutes: lead)),
      );
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.leaveReminderAddFailed);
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
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadItem(messenger, blockIndex, lines);
      if (loaded == null) return;
      final body = loaded.body;
      final time = body.blocks[blockIndex].time;
      final moved = time == null ? null : change(time);
      if (moved == null || moved == time) return;
      final edited = body.setTime(
        blockIndex,
        moved,
        entryTime: schema.dayItem.entryTime,
      );
      await _save(loaded, edited);
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.saveFailed);
    }
  }

  /// 改用備案：確認整個單位（主項目、說明、備案）沒有被改過才對調寫回
  Future<void> useAlternative(
    BuildContext context,
    int blockIndex,
    String unitMarkdown,
    int offset,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null) return;
      final body = loaded.body;
      if (blockIndex >= body.blocks.length ||
          unitMarkdownOf(body, blockIndex) != unitMarkdown) {
        await reloadStale(ref, messenger);
        return;
      }
      await _save(loaded, body.useAlternative(blockIndex, blockIndex + offset));
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.saveFailed);
    }
  }

  /// 採用或取消採用方案：確認方案那一行沒有被改過，只改那一行（同層其他方案的採用標記
  /// 一併還原）寫回
  Future<void> adoptPlan(
    BuildContext context,
    int blockIndex,
    List<String> lines,
    bool adopt,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadItem(messenger, blockIndex, lines);
      if (loaded == null) return;
      final body = loaded.body;
      final edited = adopt
          ? body.adoptPlan(blockIndex)
          : body.clearAdoption(blockIndex);
      if (edited.toText() == body.toText()) return;
      await _save(loaded, edited);
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.saveFailed);
    }
  }

  /// 點時間軸的空白處：開單項目編輯頁新增一個從 [startMinutes] 開始的項目；
  /// 按儲存才寫入，返回放棄就什麼都不改
  Future<void> addItem(BuildContext context, int startMinutes) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null || !context.mounted) return;
      await _openEditor(context, loaded, newItemStartMinutes: startMinutes);
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.saveFailed);
    }
  }

  /// 把一行連結 [link] 加進這一天：加在最後一個最上層項目後面，沒有時間。
  /// 有方案的天也加在最上層（各方案共用）。[children] 縮排在它底下。
  /// 「這附近還有」加景點時，[link] 是 `[[檔名#景點|景點]]`。
  /// 待選行程排進某天用：[link] 連回待選檔案，[children] 是勾選要帶的景點。
  /// 成功回傳 true。
  Future<bool> addLinkToDay(
    BuildContext context,
    String link, {
    List<String> children = const [],
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null) return false;
      final edited = addWishlistToDayBody(loaded.body, link, children);
      await _save(loaded, edited);
      return true;
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.addFailed);
      return false;
    }
  }

  /// 記一筆當天的花費：問金額與品項，加在這一天最後一個最上層項目後面
  /// （`花費：金額 品項`，沒有時間）
  Future<void> addExpense(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final expenses = schema.dayItem.expenses;
    final entered = await showExpenseDialog(context, expenses);
    if (entered == null) return;
    try {
      final loaded = await _loadDay(messenger);
      if (loaded == null) return;
      final body = loaded.body;
      final edited = body.insertItemAfter(
        body.lastUnitStart,
        expenseLineText(
          expenses,
          entered.amount,
          entered.label,
          category: entered.category,
        ),
      );
      await _save(loaded, edited);
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.saveFailed);
    }
  }
}

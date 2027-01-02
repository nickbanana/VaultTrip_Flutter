import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/widgets/common/export_menu.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/itinerary/trip_notes.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/widgets/itinerary/day_todo_box.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/views/export/export_day_screen.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/widgets/common/view_source_menu.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart' show DayContent;
import 'package:vault_trip/providers/pending_todo_provider.dart';
import 'package:vault_trip/views/itinerary/todo_actions.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/widgets/itinerary/todo_section.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart';
import 'package:vault_trip/widgets/markdown/safe_content.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import '../../models/parsed_notes.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 顯示單一、已解析的行程筆記的詳細內容
class ItineraryDetailScreen extends ConsumerWidget {
  final ItineraryNote note;
  const ItineraryDetailScreen({super.key, required this.note});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 編輯單日後要看到最新內容；沒有解析結果時用進入頁面時的資料
    final latest = ref.watch(noteByPathProvider(note.filePath)).value;
    final current = latest is ItineraryNote ? latest : note;

    final schema = ref.watch(activeSchemaProvider);
    final schemaStatus = ref.watch(schemaStatusProvider).value;

    // 從 note.data 中取得所有頂層的 keys (e.g., "📋 行程概要", "✈️ 航班資訊")；
    // schema 有待辦區塊但檔案裡還沒有時，依 schema 順序補一個空的待辦區塊（新增時才寫進檔案）
    final todoHeading = schema?.itinerary.todoHeading;
    final topLevelKeys = _withTodoKey(current.data.keys.toList(), schema);
    // 旅途資料夾有自己的 schema.yml、卻沒有待辦區塊：提供啟用
    final canEnableTodos =
        schema != null &&
        todoHeading == null &&
        schemaStatus?.origin == SchemaOrigin.folder;

    return Scaffold(
      appBar: AppBar(
        title: Text(current.title),
        actions: [
          if (schema?.itinerary.shoppingHeading != null)
            IconButton(
              key: const Key('appbar-shopping'),
              tooltip: AppLocalizations.of(context).navShopping,
              icon: const Icon(Icons.shopping_basket_outlined),
              onPressed: () => openShoppingList(context),
            ),
          if (schema != null)
            ExportMenu(
              key: const Key('trip-export'),
              exportLabel: AppLocalizations.of(context).tripExportAll,
              aiRequest: _aiDays(current, schema),
              onExport: () => openExportTripScreen(context, note: current),
            ),
          ViewSourceMenu(filePath: current.filePath),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(8.0),
        itemCount: topLevelKeys.length + (canEnableTodos ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == topLevelKeys.length) {
            return _buildEnableTodos(context, ref);
          }
          final key = topLevelKeys[index];
          final value = current.data[key];

          return Card(
            margin: const EdgeInsets.symmetric(vertical: 8.0),
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 區塊標題 (H2)；文字區塊（沒有單日項目）可以編輯
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          key,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      if (schema != null &&
                          key == schema.itinerary.shoppingHeading)
                        IconButton(
                          key: const Key('open-shopping'),
                          tooltip: AppLocalizations.of(context).navShopping,
                          icon: const Icon(Icons.shopping_basket_outlined),
                          onPressed: () => openShoppingList(context),
                        ),
                      if (value is String)
                        IconButton(
                          tooltip: AppLocalizations.of(context).editNamed(key),
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => openSectionEditor(
                            context: context,
                            ref: ref,
                            filePath: current.filePath,
                            heading: key,
                          ),
                        ),
                    ],
                  ),
                  const Divider(height: 24),

                  if (todoHeading != null && key == todoHeading)
                    _buildTodos(
                      ref,
                      current,
                      value is String ? value : null,
                      schema!,
                    )
                  else ...[
                    if (schema != null &&
                        key == schema.itinerary.shoppingHeading &&
                        value is String)
                      _shoppingSummary(value),
                    _buildSectionContent(current, key, value),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 代購區塊卡片上的一行摘要（沒有核取方塊的項目不算進去）
  Widget _shoppingSummary(String body) {
    final items = shoppingItemsOfSection(body).where((i) => i.hasCheckbox);
    if (items.isEmpty) return const SizedBox.shrink();
    final bought = items.where((i) => i.done).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        activeL10n.boughtOfFull(bought, items.length),
        key: const Key('shopping-card-summary'),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  /// [keys]（檔案裡有的區塊）加上 schema 的待辦區塊：已經有就不動；沒有就放在
  /// schema 順序裡排在它後面的第一個區塊之前，都沒有就放最後
  List<String> _withTodoKey(List<String> keys, VaultSchema? schema) {
    final heading = schema?.itinerary.todoHeading;
    if (schema == null || heading == null || keys.contains(heading)) {
      return keys;
    }
    final order = schema.itinerary.sections.map((s) => s.heading).toList();
    final later = order.skip(order.indexOf(heading) + 1).toSet();
    final at = keys.indexWhere(later.contains);
    return [...keys]..insert(at == -1 ? keys.length : at, heading);
  }

  /// 待辦區塊：勾選、點內容編輯、新增
  Widget _buildTodos(
    WidgetRef ref,
    ItineraryNote current,
    String? body,
    VaultSchema schema,
  ) {
    final actions = TodoActions(ref: ref, note: current, schema: schema);
    final movable = actions.migratable.length;
    return Builder(
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TodoSectionView(
            todos: [
              for (final t in todosOfSection(body))
                withPendingDone(
                  ref.watch(pendingTodoDoneProvider),
                  current.filePath,
                  t,
                ),
            ],
            onToggle: (todo, done) => actions.toggle(context, todo, done),
            onEdit: (todo) => actions.edit(context, todo),
            onAdd: () => actions.add(context),
          ),
          // 其他區塊裡還有核取項目：可以搬進來（預覽、逐項勾選）
          if (movable > 0)
            TextButton.icon(
              key: const Key('migrate-todos'),
              onPressed: () => actions.migrate(context),
              icon: const Icon(Icons.drive_file_move_outline),
              label: Text(
                AppLocalizations.of(context).todoMoveInCount(movable),
              ),
            ),
        ],
      ),
    );
  }

  /// schema.yml 還沒有待辦區塊：確認後加入（原檔先備份到隱藏資料夾）
  Widget _buildEnableTodos(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8.0),
      child: ListTile(
        leading: const Icon(Icons.checklist),
        title: Text(AppLocalizations.of(context).todoEnableTitle),
        subtitle: Text(AppLocalizations.of(context).todoEnableBody),
        trailing: FilledButton.tonal(
          key: const Key('enable-todos'),
          onPressed: () => _enableTodos(context, ref),
          child: Text(AppLocalizations.of(context).commonEnable),
        ),
      ),
    );
  }

  Future<void> _enableTodos(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: AppLocalizations.of(context).todoEnableTitle,
      message: AppLocalizations.of(context).todoEnableMessage,
      confirmLabel: AppLocalizations.of(context).commonEnable,
      confirmKey: const Key('enable-todos-confirm'),
    );
    if (!ok) return;
    try {
      final backup = await ref.read(schemaActionsProvider).enableTodos();
      messenger.showMessage(l10n.todoEnabledBackup(backup));
    } on SchemaPatchException catch (e) {
      messenger.showMessage(e.message);
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.enableFailed);
    }
  }

  /// 根據 value 的類型 (List 或 String) 回傳對應的 Widget
  Widget _buildSectionContent(
    ItineraryNote current,
    String section,
    dynamic value,
  ) {
    if (value is List) {
      final items = value.cast<Map<String, dynamic>>();
      if (items.isEmpty) {
        return Text(
          activeL10n.blockEmpty,
          style: TextStyle(color: Colors.grey),
        );
      }
      // 只有單日項目列表才需要 schema（用來組出日期標題）
      return Consumer(
        builder: (context, ref, _) {
          final schema = ref.watch(activeSchemaProvider);
          if (schema == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return _buildDays(context, ref, current, section, items, schema);
        },
      );
    }

    if (value is String && value.trim().isNotEmpty) {
      return VaultMarkdownBlock(data: value, sourcePath: current.filePath);
    }

    return Text(activeL10n.blockEmpty, style: TextStyle(color: Colors.grey));
  }

  Widget _buildDays(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    VaultSchema schema,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < items.length; index++)
          _buildDay(context, ref, current, section, items, index, schema),
        Padding(
          padding: const EdgeInsets.only(top: 8.0),
          child: TextButton.icon(
            onPressed: () => _addDay(context, ref, current, items, schema),
            icon: const Icon(Icons.add),
            label: Text(AppLocalizations.of(context).dayNew),
          ),
        ),
      ],
    );
  }

  Widget _buildDay(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
  ) {
    final day = DayItemView(schema.dayItem, items[index]);
    final dayContent = day.content;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      // 使用 Markdown 來渲染 H3 標題，保持樣式一致
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: MarkdownBlock(
                  data: day.title,
                  config: MarkdownConfig(
                    configs: [
                      ...safeContentConfigs(
                        context,
                        MarkdownConfig.defaultConfig,
                        sourcePath: current.filePath,
                      ),
                      H3Config(
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: Key('open-day-$index'),
                tooltip: AppLocalizations.of(
                  context,
                ).dayPageNamed(_plainTitle(day.title)),
                icon: const Icon(Icons.open_in_full),
                onPressed: () => openDayScreen(
                  context,
                  note: current,
                  section: section,
                  index: index,
                ),
              ),
              IconButton(
                tooltip: AppLocalizations.of(
                  context,
                ).editNamed(_plainTitle(day.title)),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _editDay(
                  context,
                  ref,
                  current,
                  section,
                  items,
                  index,
                  schema,
                  day.title,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: AppLocalizations.of(
                  context,
                ).moreNamed(_plainTitle(day.title)),
                onSelected: (_) => _deleteDay(
                  context,
                  ref,
                  current,
                  section,
                  items,
                  index,
                  schema,
                  day.title,
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(AppLocalizations.of(context).dayDelete),
                  ),
                ],
              ),
            ],
          ),
          if (dayContent != null && dayContent.isNotEmpty)
            _buildTimeHints(
              dayContent,
              () => _editDay(
                context,
                ref,
                current,
                section,
                items,
                index,
                schema,
                day.title,
              ),
            ),
          // 涵蓋這一天的待辦（可能寫在別份行程筆記）
          if (day.date != null)
            Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              child: DayTodoBox(
                todos: uniqueTodos(
                  todosCovering(
                    collectTodos(
                      tripNotesWith(
                        ref.watch(parsedNotesProvider).value?.notes ?? const [],
                        current,
                      ),
                      schema,
                    ),
                    day.date!,
                  ),
                ),
              ),
            ),
          if (dayContent != null && dayContent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              // 縮小版（唯讀）：點時間軸開單日頁，編輯都在單日頁
              child: DayContent(
                content: dayContent,
                sourcePath: current.filePath,
                onOpenDay: () => openDayScreen(
                  context,
                  note: current,
                  section: section,
                  index: index,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 這一天的時間提示（沒有依時間排好、或時間重疊）；點了開啟編輯。都沒有就不顯示
  Widget _buildTimeHints(String content, VoidCallback onTap) {
    final body = DayBody.parse(content);
    final overlaps = body.findOverlaps().length;
    final unsorted = !body.isSortedByTime();
    if (overlaps == 0 && !unsorted) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 8.0, top: 4.0),
      child: Wrap(
        spacing: 8,
        children: [
          if (unsorted)
            ActionChip(
              key: const Key('time-hint-unsorted'),
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.swap_vert, size: 16),
              label: Text(activeL10n.timesUnsorted),
              onPressed: onTap,
            ),
          if (overlaps > 0)
            ActionChip(
              key: const Key('time-hint-overlap'),
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.warning_amber_outlined, size: 16),
              label: Text(activeL10n.timesOverlap(overlaps)),
              onPressed: onTap,
            ),
        ],
      ),
    );
  }

  /// 在最新的檔案內容裡定位這一天，找到才開啟編輯畫面
  Future<void> _editDay(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
    String title,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final content = await storage.readString(current.filePath);
      final data = items[index];
      final day = locateDay(
        content: content,
        schema: schema,
        section: section,
        data: data,
        occurrence: items.take(index).where((d) => mapEquals(d, data)).length,
      );
      if (day == null) {
        await reloadStale(ref, messenger);
        return;
      }
      final block = resolveDay(content, schema, day)!;
      await navigator.push<bool>(
        MaterialPageRoute(
          builder: (_) => EditDayScreen(
            filePath: current.filePath,
            title: title,
            day: day,
            initialBody: dayBodyOf(block),
          ),
        ),
      );
    } catch (e) {
      recordError(e);
      messenger.showMessage(l10n.cantReadWithError(e));
    }
  }

  String _plainTitle(String title) => title.replaceFirst(RegExp(r'^#+\s*'), '');

  /// 選日期、寫入只有標題行的新單日，然後開啟編輯畫面輸入內容
  Future<void> _addDay(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    List<Map<String, dynamic>> items,
    VaultSchema schema,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    if (schema.dayItem.dateKeys == null) {
      messenger.showMessage(noDayDateMessage);
      return;
    }
    final date = await showDatePicker(
      context: context,
      initialDate: nextDayDate(items, DateTime.now(), schema.dayItem),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: AppLocalizations.of(context).dayNewWhich,
    );
    if (date == null) return;
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      await addDay(
        storage: storage,
        path: current.filePath,
        schema: schema,
        date: date,
      );
      await reloadParsedNotes(ref);
      final content = await storage.readString(current.filePath);
      final day = dayRefForDate(content: content, schema: schema, date: date);
      final block = day == null ? null : resolveDay(content, schema, day);
      if (day == null || block == null) return;
      await navigator.push<bool>(
        MaterialPageRoute(
          builder: (_) => EditDayScreen(
            filePath: current.filePath,
            title: block.raw.split('\n').first.trim(),
            day: day,
            initialBody: dayBodyOf(block),
          ),
        ),
      );
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.dayAddFailed);
    }
  }

  /// 確認後刪除這一天（含底下的內容）
  Future<void> _deleteDay(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
    String title,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final lines = (DayItemView(schema.dayItem, items[index]).content ?? '')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .length;
    final confirmed = await confirmDialog(
      context,
      title: AppLocalizations.of(context).dayDeleteQuestion(_plainTitle(title)),
      message: lines == 0
          ? AppLocalizations.of(context).dayEmpty
          : AppLocalizations.of(context).dayDeleteLines(lines),
      confirmLabel: AppLocalizations.of(context).commonDelete,
    );
    if (!confirmed) return;
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final content = await storage.readString(current.filePath);
      final data = items[index];
      final day = locateDay(
        content: content,
        schema: schema,
        section: section,
        data: data,
        occurrence: items.take(index).where((d) => mapEquals(d, data)).length,
      );
      if (day == null) throw const DayNotFoundException();
      await removeDay(
        storage: storage,
        path: current.filePath,
        schema: schema,
        ref: day,
      );
      await reloadParsedNotes(ref);
      messenger.showMessage(l10n.dayDeleted(_plainTitle(title)));
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.dayDeleteFailed);
    }
  }
}

/// 這份行程的第一天到最後一天（最多 [aiMaxDays] 天）；沒有任何日期為 null
AiDays? _aiDays(ItineraryNote note, VaultSchema schema) {
  final days = collectCalendarDays([note], schema);
  if (days.isEmpty) return null;
  final from = days.first.date, last = days.last.date;
  final limit = DateTime(from.year, from.month, from.day + aiMaxDays - 1);
  return AiDays(from, last.isAfter(limit) ? limit : last);
}

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/widgets/itinerary/trip_expense_card.dart';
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
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import '../../models/parsed_notes.dart';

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

    // 整趟旅途（所有行程筆記）的花費；沒有花費就不佔位置
    final tripDays = schema == null
        ? const <TripDayExpenses>[]
        : tripExpenses([
            for (final n
                in ref.watch(parsedNotesProvider).value?.notes ?? const [])
              if (n is ItineraryNote)
                if (n.filePath == current.filePath) current else n,
          ], schema);
    final lead = tripDays.isEmpty ? 0 : 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(current.title),
        actions: [
          if (schema?.itinerary.shoppingHeading != null)
            IconButton(
              key: const Key('appbar-shopping'),
              tooltip: '代購清單',
              icon: const Icon(Icons.shopping_basket_outlined),
              onPressed: () => openShoppingList(context),
            ),
          IconButton(
            key: const Key('trip-export'),
            tooltip: '匯出整份行程',
            icon: const Icon(Icons.ios_share),
            onPressed: schema == null
                ? null
                : () => openExportTripScreen(context, note: current),
          ),
          ViewSourceMenu(filePath: current.filePath),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(8.0),
        itemCount: topLevelKeys.length + (canEnableTodos ? 1 : 0) + lead,
        itemBuilder: (context, listIndex) {
          if (lead == 1 && listIndex == 0) {
            return TripExpenseCard(
              days: tripDays,
              schema: schema!.dayItem.expenses,
            );
          }
          final index = listIndex - lead;
          if (index == topLevelKeys.length) {
            return _buildEnableTodos(context, ref);
          }
          final key = topLevelKeys[index];
          final value = current.data[key];

          // 根據 value 的類型，動態決定如何渲染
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
                          tooltip: '代購清單',
                          icon: const Icon(Icons.shopping_basket_outlined),
                          onPressed: () => openShoppingList(context),
                        ),
                      if (value is String)
                        IconButton(
                          tooltip: '編輯 $key',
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

                  // --- 動態渲染區塊內容 ---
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
        '已買 $bought／${items.length}',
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
              label: Text('從其他區塊搬入（$movable）'),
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
        title: const Text('啟用待辦事項'),
        subtitle: const Text('旅途資料夾的 schema.yml 還沒有待辦區塊'),
        trailing: FilledButton.tonal(
          key: const Key('enable-todos'),
          onPressed: () => _enableTodos(context, ref),
          child: const Text('啟用'),
        ),
      ),
    );
  }

  Future<void> _enableTodos(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('啟用待辦事項'),
        content: const Text(
          '會在旅途資料夾的 schema.yml 加入「✅ 待辦事項」區塊（只加兩行，其餘不動）。'
          '修改前會先把原檔備份到 .vault_trip/backups/ 底下。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            key: const Key('enable-todos-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('啟用'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final backup = await ref.read(schemaActionsProvider).enableTodos();
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('已啟用待辦事項，原檔備份在 $backup')));
    } on SchemaPatchException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      _showError(messenger, e, '啟用失敗');
    }
  }

  /// 根據 value 的類型 (List 或 String) 回傳對應的 Widget
  Widget _buildSectionContent(
    ItineraryNote current,
    String section,
    dynamic value,
  ) {
    // Case 1: value 是一個「行程單日」項目列表
    if (value is List) {
      final items = value.cast<Map<String, dynamic>>();
      if (items.isEmpty) {
        return const Text('此區塊沒有內容。', style: TextStyle(color: Colors.grey));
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

    // Case 2: value 是一個單純的 Markdown 字串區塊
    if (value is String && value.trim().isNotEmpty) {
      return VaultMarkdownBlock(data: value, sourcePath: current.filePath);
    }

    // 如果區塊是空的或類型未知
    return const Text('此區塊沒有內容。', style: TextStyle(color: Colors.grey));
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
            label: const Text('新增一天'),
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
                tooltip: '單日頁 ${_plainTitle(day.title)}',
                icon: const Icon(Icons.open_in_full),
                onPressed: () => openDayScreen(
                  context,
                  note: current,
                  section: section,
                  index: index,
                ),
              ),
              IconButton(
                tooltip: '編輯 ${day.title.replaceFirst(RegExp(r'^#+\s*'), '')}',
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
                tooltip: '更多 ${_plainTitle(day.title)}',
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
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('刪除這一天')),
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
          // 涵蓋這一天的待辦（來自這份行程的待辦區塊）
          if (day.date != null)
            Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              child: DayTodoBox(
                todos: todosCovering(
                  collectTodos([current], schema),
                  day.date!,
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
              label: const Text('時間沒有依順序排列'),
              onPressed: onTap,
            ),
          if (overlaps > 0)
            ActionChip(
              key: const Key('time-hint-overlap'),
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.warning_amber_outlined, size: 16),
              label: Text('$overlaps 組時間重疊'),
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
    final navigator = Navigator.of(context);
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
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text(dayNotEditableMessage)));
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
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('無法讀取：$e')));
    }
  }

  String _plainTitle(String title) => title.replaceFirst(RegExp(r'^#+\s*'), '');

  Future<void> _reload(WidgetRef ref) => reloadParsedNotes(ref);

  void _showError(
    ScaffoldMessengerState messenger,
    Object error,
    String what,
  ) => showDayEditError(messenger, error, what);

  /// 選日期、寫入只有標題行的新單日，然後開啟編輯畫面輸入內容
  Future<void> _addDay(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    List<Map<String, dynamic>> items,
    VaultSchema schema,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (schema.dayItem.dateKeys == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(noDayDateMessage)));
      return;
    }
    final date = await showDatePicker(
      context: context,
      initialDate: nextDayDate(items, DateTime.now(), schema.dayItem),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: '新增哪一天？',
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
      await _reload(ref);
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
      _showError(messenger, e, '無法新增');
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
    final lines = (DayItemView(schema.dayItem, items[index]).content ?? '')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('刪除「${_plainTitle(title)}」？'),
        content: Text(lines == 0 ? '這一天沒有內容。' : '會一併刪除底下 $lines 行內容，無法復原。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('刪除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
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
      await _reload(ref);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('已刪除「${_plainTitle(title)}」')));
    } catch (e) {
      _showError(messenger, e, '無法刪除');
    }
  }
}

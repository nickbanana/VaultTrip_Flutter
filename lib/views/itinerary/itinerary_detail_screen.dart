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
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/item_edit_sheet.dart';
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

    // 從 note.data 中取得所有頂層的 keys (e.g., "📋 行程概要", "✈️ 航班資訊")
    final topLevelKeys = current.data.keys.toList();

    return Scaffold(
      appBar: AppBar(title: Text(current.title)),
      body: ListView.builder(
        padding: const EdgeInsets.all(8.0),
        itemCount: topLevelKeys.length,
        itemBuilder: (context, index) {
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
                  _buildSectionContent(current, key, value),
                ],
              ),
            ),
          );
        },
      ),
    );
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
          if (dayContent != null && dayContent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              child: DayContent(
                content: dayContent,
                sourcePath: current.filePath,
                onEditItem: (blockIndex, lines) => _editItem(
                  context,
                  ref,
                  current,
                  section,
                  items,
                  index,
                  schema,
                  blockIndex,
                  lines,
                ),
                onMoveItem: (blockIndex, lines, startMinutes) => _retimeItem(
                  context,
                  ref,
                  current,
                  section,
                  items,
                  index,
                  schema,
                  blockIndex,
                  lines,
                  (time) => movedRange(time, startMinutes),
                ),
                onResizeItem: (blockIndex, lines, endMinutes) => _retimeItem(
                  context,
                  ref,
                  current,
                  section,
                  items,
                  index,
                  schema,
                  blockIndex,
                  lines,
                  (time) => resizedRange(time, endMinutes),
                ),
                onAddItem: (startMinutes) => _addItem(
                  context,
                  ref,
                  current,
                  section,
                  items,
                  index,
                  schema,
                  startMinutes,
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

  /// 在最新的檔案內容裡找到 [items] 的第 [index] 天，連同它標題之後的內容；
  /// 找不到（檔案已被改過）時顯示說明並回傳 null
  Future<({VaultStorage storage, DayRef day, DayBody body})?> _loadDay(
    WidgetRef ref,
    ScaffoldMessengerState messenger,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
  ) async {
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
      return null;
    }
    final body = DayBody.parse(dayBodyOf(resolveDay(content, schema, day)!));
    return (storage: storage, day: day, body: body);
  }

  /// 開編輯面板改 [blockIndex] 的項目，完成後只改這一天的內容寫回
  Future<void> _saveFromSheet(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    VaultSchema schema,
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
      path: current.filePath,
      schema: schema,
      ref: loaded.day,
      body: edited.toText(),
    );
    await _reload(ref);
  }

  /// 點時間軸（含全日區）上的項目：在最新的檔案內容裡找到那一行，開編輯面板，
  /// 完成後只改那一行寫回
  Future<void> _editItem(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
    int blockIndex,
    List<String> lines,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final loaded = await _loadDay(
        ref,
        messenger,
        current,
        section,
        items,
        index,
        schema,
      );
      if (loaded == null) return;
      final body = loaded.body;
      // 檔案裡那個位置的項目要和畫面上點的是同一行，否則內容已經變了
      if (blockIndex >= body.blocks.length ||
          !body.blocks[blockIndex].isItem ||
          !listEquals(body.blocks[blockIndex].lines, lines)) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text(dayNotEditableMessage)));
        return;
      }
      if (!context.mounted) return;
      await _saveFromSheet(
        context,
        ref,
        current,
        schema,
        loaded,
        body,
        blockIndex,
      );
    } catch (e) {
      _showError(messenger, e, '儲存失敗');
    }
  }

  /// 拖曳時間軸上的項目換時間或調整時長：確認檔案裡那一行沒有被改過，
  /// 只把行首時間換成 [change] 算出的新時間寫回，其餘字元不動
  Future<void> _retimeItem(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
    int blockIndex,
    List<String> lines,
    TimeRange? Function(TimeRange time) change,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final loaded = await _loadDay(
        ref,
        messenger,
        current,
        section,
        items,
        index,
        schema,
      );
      if (loaded == null) return;
      final body = loaded.body;
      if (blockIndex >= body.blocks.length ||
          !body.blocks[blockIndex].isItem ||
          !listEquals(body.blocks[blockIndex].lines, lines)) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text(dayNotEditableMessage)));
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
        path: current.filePath,
        schema: schema,
        ref: loaded.day,
        body: edited.toText(),
      );
      await _reload(ref);
    } catch (e) {
      _showError(messenger, e, '儲存失敗');
    }
  }

  /// 點時間軸的空白處：在這一天的最後新增一個從 [startMinutes] 開始的項目，
  /// 開編輯面板輸入內容；按完成才寫入，取消就什麼都不改
  Future<void> _addItem(
    BuildContext context,
    WidgetRef ref,
    ItineraryNote current,
    String section,
    List<Map<String, dynamic>> items,
    int index,
    VaultSchema schema,
    int startMinutes,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final loaded = await _loadDay(
        ref,
        messenger,
        current,
        section,
        items,
        index,
        schema,
      );
      if (loaded == null || !context.mounted) return;
      var body = loaded.body;
      final at = body.insertedIndex(body.lastUnitStart);
      body = body.insertItemAfter(body.lastUnitStart, '');
      body = body.setTime(
        at,
        TimeRange(ClockTime(startMinutes)),
        entryTime: schema.dayItem.entryTime,
      );
      await _saveFromSheet(context, ref, current, schema, loaded, body, at);
    } catch (e) {
      _showError(messenger, e, '儲存失敗');
    }
  }

  /// 重新載入解析結果；寫入已經成功，失敗只記錄（行程頁可以下拉重整）
  Future<void> _reload(WidgetRef ref) async {
    try {
      await ref.read(parsedNotesProvider.notifier).updateNotes();
    } catch (e) {
      debugPrint('重新載入筆記失敗: $e');
    }
  }

  String _plainTitle(String title) => title.replaceFirst(RegExp(r'^#+\s*'), '');

  void _showError(ScaffoldMessengerState messenger, Object error, String what) {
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

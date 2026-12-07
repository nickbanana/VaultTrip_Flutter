import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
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

    // 從 note.data 中取得所有頂層的 keys (e.g., "📋 行程概要", "✈️ 航班資訊")
    final topLevelKeys = current.data.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(current.title),
      ),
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
                  // 區塊標題 (H2)
                  Text(
                    key,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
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
            ],
          ),
          if (dayContent != null && dayContent.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 8.0, top: 4.0),
              child: VaultMarkdownBlock(
                data: dayContent,
                sourcePath: current.filePath,
              ),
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
}

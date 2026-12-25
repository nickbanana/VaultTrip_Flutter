import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/views/location/missing_coordinates_screen.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_trip/services/share/tabelog_share.dart';
import 'package:vault_trip/views/location/location_item_detail_screen.dart';
import 'package:vault_trip/widgets/common/view_source_menu.dart';
import 'package:vault_trip/widgets/map/location_map_widget.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';

class LocationDetailScreen extends ConsumerStatefulWidget {
  final LocationNote note;

  /// 從景點連結進來時，要讓地圖對準的景點名稱
  final String? focusName;

  const LocationDetailScreen({super.key, required this.note, this.focusName});

  @override
  ConsumerState<LocationDetailScreen> createState() =>
      _LocationDetailScreenState();
}

/// 預約狀態與座標篩選
enum _ReservedFilter {
  all('全部'),
  reserved('已預約'),
  unreserved('未預約'),
  noCoordinates('沒座標');

  final String label;
  const _ReservedFilter(this.label);

  bool matches(PlaceItemView item) => switch (this) {
    _ReservedFilter.all => true,
    _ReservedFilter.reserved => item.reserved,
    _ReservedFilter.unreserved => !item.reserved,
    _ReservedFilter.noCoordinates => isMissingCoordinates(item),
  };
}

class _LocationDetailScreenState extends ConsumerState<LocationDetailScreen> {
  _ReservedFilter _filter = _ReservedFilter.all;

  /// 【全新】輔助函式，從可能是 Markdown 格式的字串中提取出純 URL
  String? _extractUrl(String? rawString) {
    if (rawString == null || rawString.isEmpty) {
      return null;
    }
    // 正規表示式，用於匹配 [Link Text](URL) 格式並捕獲 URL
    final regex = RegExp(r'\[.*\]\(((?:[^()]|\([^()]*\))*)\)');
    final match = regex.firstMatch(rawString);

    if (match != null && match.groupCount >= 1) {
      // 如果匹配成功，回傳第一個捕獲組 (括號裡的內容)
      return match.group(1);
    }

    // 如果不符合 Markdown 格式，但看起來像一個 URL，就直接回傳
    if (rawString.trim().startsWith('http')) {
      return rawString.trim();
    }

    // 如果都失敗，回傳 null
    return null;
  }

  Future<void> _launchUrl(BuildContext context, String? urlString) async {
    final cleanUrl = _extractUrl(urlString);
    if (cleanUrl == null || cleanUrl.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('沒有提供網址')));
      return;
    }
    final Uri? uri = Uri.tryParse(cleanUrl);

    // Tabelog 店家先試著用食べログ app 開；沒裝或失敗就退回網址
    final appUri = uri == null ? null : tabelogAppUri(uri);
    if (appUri != null) {
      try {
        if (await launchUrl(appUri, mode: LaunchMode.externalApplication)) {
          return;
        }
      } catch (_) {}
    }

    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('無法開啟網址: $urlString')));
    }
  }

  Future<void> _navigate(BuildContext context, Uri uri) async {
    if (await openDirections(uri) || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('無法開啟 Google 地圖')));
  }

  @override
  Widget build(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    // 新增景點後要看到最新內容；沒有解析結果時用進入頁面時的資料
    final latest = ref.watch(noteByPathProvider(widget.note.filePath)).value;
    final note = latest is LocationNote ? latest : widget.note;
    if (schema == null) {
      return Scaffold(
        appBar: AppBar(title: Text(note.title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    PlaceItemView viewOf(Map<String, dynamic> data) =>
        PlaceItemView(schema.placeItem, data);

    // 從 note.data 中取得所有頂層的 keys (也就是 H2 分類標題)
    final categoryKeys = note.data.keys.toList();

    // 收集所有景點項目用於地圖顯示
    final List<PlaceItemView> allItems = [];
    for (var categoryKey in categoryKeys) {
      final categoryValue = note.data[categoryKey];
      if (categoryValue is List) {
        allItems.addAll(categoryValue.cast<Map<String, dynamic>>().map(viewOf));
      }
    }

    final unit = budgetUnit(schema.placeItem);
    // 沒有座標欄位的 schema 補不了座標，不提供這個篩選
    final missingCount = canWriteCoordinates(schema)
        ? allItems.where(isMissingCoordinates).length
        : 0;
    // 補完最後一個後，篩選還停在「沒座標」就退回全部
    final filter = _filter == _ReservedFilter.noCoordinates && missingCount == 0
        ? _ReservedFilter.all
        : _filter;
    final visibleItems = allItems.where(filter.matches).toList();
    final hasBudget = !summarizeBudget(allItems).isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(note.title),
        actions: [ViewSourceMenu(filePath: note.filePath)],
      ),
      floatingActionButton: placeSectionsOf(note, schema).isEmpty
          ? null
          : FloatingActionButton(
              tooltip: '新增景點',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => AddPlaceScreen(note: note)),
              ),
              child: const Icon(Icons.add),
            ),
      body: Column(
        children: [
          // 地圖區域 - 固定在頂部
          LocationListMapWidget(
            items: allItems,
            regionName: note.title,
            height: 300,
            focusName: widget.focusName,
          ),
          _FilterBar(
            filter: filter,
            missingCount: missingCount,
            onChanged: (value) => setState(() => _filter = value),
            summary: hasBudget ? summarizeBudget(visibleItems) : null,
            unit: unit,
          ),
          // 可滾動的內容區域
          Expanded(
            child: ListView.builder(
              // 底部留白，最後一個項目不被新增按鈕蓋住
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
              itemCount: categoryKeys.length,
              itemBuilder: (context, index) {
                final categoryKey = categoryKeys[index];
                final categoryValue = note.data[categoryKey];

                // --- 根據 value 的類型，動態決定要渲染的 Widget ---

                // Case 1: 如果 value 是一個 List，代表這是一個包含多個景點項目的分類
                if (categoryValue is List) {
                  final items = categoryValue
                      .cast<Map<String, dynamic>>()
                      .map(viewOf)
                      .where(filter.matches)
                      .toList();

                  // 沒有項目（或被篩選掉了）就不顯示這個區塊
                  if (items.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  final subtotal = summarizeBudget(items);

                  return Card(
                    margin: const EdgeInsets.symmetric(
                      vertical: 8.0,
                      horizontal: 8.0,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      key: PageStorageKey(categoryKey), // 幫助記住展開/收合狀態
                      initiallyExpanded: true, // 預設展開
                      title: Text(
                        categoryKey,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      subtitle: subtotal.isEmpty
                          ? null
                          : Text(
                              '預算 ${formatAmount(subtotal.total)}${unit == null ? '' : ' $unit'}',
                            ),
                      children: items.map((item) {
                        // 透過 schema 的角色取值，不依賴 key 的名稱
                        final name = item.name ?? '無名稱';
                        final url = item.mapsUrl;
                        final remarks = item.note;

                        final amount = parseAmount(item.budget);
                        final details = [
                          if (amount != null)
                            '${formatAmount(amount)}${unit == null ? '' : ' $unit'}',
                          if (remarks != null && remarks.isNotEmpty) remarks,
                        ];
                        return ListTile(
                          leading: item.reserved
                              ? Icon(
                                  Icons.check_box,
                                  color: Theme.of(context).colorScheme.primary,
                                )
                              : null,
                          title: Text(name),
                          subtitle: details.isEmpty
                              ? null
                              : Text(details.join(' · ')),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item.directionsUri case final uri?)
                                IconButton(
                                  icon: const Icon(Icons.directions_transit),
                                  onPressed: () => _navigate(context, uri),
                                  tooltip: '導航（大眾運輸）',
                                ),
                              if (_extractUrl(url) != null)
                                IconButton(
                                  icon: const Icon(Icons.link),
                                  selectedIcon: const Icon(Icons.link_outlined),
                                  onPressed: () => _launchUrl(context, url),
                                  tooltip: '開啟網址',
                                ),
                            ],
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => LocationItemDetailScreen(
                                  item: item,
                                  sourcePath: note.filePath,
                                  section: categoryKey,
                                  // 用未篩選的清單算順位
                                  occurrence: categoryValue
                                      .cast<Map<String, dynamic>>()
                                      .takeWhile(
                                        (d) => !identical(d, item.data),
                                      )
                                      .where((d) => mapEquals(d, item.data))
                                      .length,
                                ),
                              ),
                            );
                            // 未來可以在這裡增加點擊後的互動，例如開啟網址或地圖
                          },
                        );
                      }).toList(),
                    ),
                  );
                }

                // Case 2: 如果 value 是 String，代表這是一個單純的文字內容區塊 (例如備註)
                if (categoryValue is String) {
                  final isEmpty = categoryValue.trim().isEmpty;
                  return Card(
                    margin: const EdgeInsets.symmetric(
                      vertical: 8.0,
                      horizontal: 8.0,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  categoryKey,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: '編輯 $categoryKey',
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => openSectionEditor(
                                  context: context,
                                  ref: ref,
                                  filePath: note.filePath,
                                  heading: categoryKey,
                                  note: SectionNote.placeList,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          if (isEmpty)
                            const Text(
                              '此區塊沒有內容。',
                              style: TextStyle(color: Colors.grey),
                            )
                          else
                            // 直接使用 MarkdownBody 渲染文字內容
                            VaultMarkdownBlock(
                              data: categoryValue,
                              sourcePath: note.filePath,
                            ),
                        ],
                      ),
                    ),
                  );
                }

                // 如果遇到其他未知的資料類型，就不顯示
                return const SizedBox.shrink();
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 預約狀態篩選與預算合計
class _FilterBar extends StatelessWidget {
  final _ReservedFilter filter;
  final int missingCount;
  final ValueChanged<_ReservedFilter> onChanged;

  /// 目前篩選結果的預算合計；整份清單都沒填預算時為 null（不顯示）
  final BudgetSummary? summary;
  final String? unit;

  const _FilterBar({
    required this.filter,
    required this.missingCount,
    required this.onChanged,
    required this.summary,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final suffix = unit == null ? '' : ' $unit';
    final summary = this.summary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final option in _ReservedFilter.values)
                if (option != _ReservedFilter.noCoordinates || missingCount > 0)
                  ChoiceChip(
                    key: Key('filter-${option.name}'),
                    label: Text(
                      option == _ReservedFilter.noCoordinates
                          ? '${option.label} ($missingCount)'
                          : option.label,
                    ),
                    selected: filter == option,
                    onSelected: (_) => onChanged(option),
                  ),
            ],
          ),
          if (filter == _ReservedFilter.noCoordinates)
            TextButton.icon(
              key: const Key('open-missing-coordinates'),
              icon: const Icon(Icons.add_location_alt_outlined),
              label: const Text('逐個補座標'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MissingCoordinatesScreen(),
                ),
              ),
            ),
          if (summary != null && !summary.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '預算合計 ${formatAmount(summary.total)}$suffix'
                '（已預約 ${formatAmount(summary.reservedTotal)}$suffix，'
                '未預約 ${formatAmount(summary.unreservedTotal)}$suffix）',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

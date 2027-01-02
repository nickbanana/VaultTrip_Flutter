import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/external_link.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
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
import 'package:vault_trip/l10n/app_localizations.dart';

class LocationDetailScreen extends ConsumerStatefulWidget {
  final LocationNote note;

  /// 從景點連結進來時，要讓地圖對準的景點名稱
  final String? focusName;

  LocationDetailScreen({super.key, required this.note, this.focusName});

  @override
  ConsumerState<LocationDetailScreen> createState() =>
      _LocationDetailScreenState();
}

/// 預約狀態與座標篩選
enum _ReservedFilter {
  all,
  reserved,
  unreserved,
  noCoordinates;

  String label(AppLocalizations l10n) => switch (this) {
    all => l10n.filterAll,
    reserved => l10n.filterReserved,
    unreserved => l10n.filterUnreserved,
    noCoordinates => l10n.filterNoCoordinates,
  };

  bool matches(PlaceItemView item) => switch (this) {
    _ReservedFilter.all => true,
    _ReservedFilter.reserved => item.reserved,
    _ReservedFilter.unreserved => !item.reserved,
    _ReservedFilter.noCoordinates => isMissingCoordinates(item),
  };
}

class _LocationDetailScreenState extends ConsumerState<LocationDetailScreen> {
  _ReservedFilter _filter = _ReservedFilter.all;

  /// 從可能是 Markdown 格式的字串中提取出純 URL
  String? _extractUrl(String? rawString) {
    if (rawString == null || rawString.isEmpty) {
      return null;
    }
    // 正規表示式，用於匹配 [Link Text](URL) 格式並捕獲 URL
    final regex = RegExp(r'\[.*\]\(((?:[^()]|\([^()]*\))*)\)');
    final match = regex.firstMatch(rawString);

    if (match != null && match.groupCount >= 1) {
      return match.group(1);
    }

    if (rawString.trim().startsWith('http')) {
      return rawString.trim();
    }

    return null;
  }

  Future<void> _launchUrl(BuildContext context, String? urlString) async {
    final cleanUrl = _extractUrl(urlString);
    if (cleanUrl == null || cleanUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).placeNoUrl)),
      );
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

    if (!await openExternalLink(cleanUrl) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context).placeOpenUrlFailed(urlString!),
          ),
        ),
      );
    }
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
        actions: [
          IconButton(
            key: const Key('place-list-ai'),
            tooltip: AppLocalizations.of(context).exportMenuAi,
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () => AiProvideScreen.open(context, [
              AiPlaces(list: aiNoteName(note.filePath)),
            ]),
          ),
          ViewSourceMenu(filePath: note.filePath),
        ],
      ),
      floatingActionButton: placeSectionsOf(note, schema).isEmpty
          ? null
          : FloatingActionButton(
              tooltip: AppLocalizations.of(context).placeAdd,
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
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
                              AppLocalizations.of(context).budgetOf(
                                '${formatAmount(subtotal.total)}${unit == null ? '' : ' $unit'}',
                              ),
                            ),
                      children: items.map((item) {
                        // 透過 schema 的角色取值，不依賴 key 的名稱
                        final name =
                            item.name ??
                            AppLocalizations.of(context).placeNoName;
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
                                  onPressed: () =>
                                      openDirectionsOrTell(context, uri),
                                  tooltip: AppLocalizations.of(
                                    context,
                                  ).navigateTransit,
                                ),
                              if (_extractUrl(url) != null)
                                IconButton(
                                  icon: const Icon(Icons.link),
                                  selectedIcon: const Icon(Icons.link_outlined),
                                  onPressed: () => _launchUrl(context, url),
                                  tooltip: AppLocalizations.of(
                                    context,
                                  ).placeOpenUrl,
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
                                tooltip: AppLocalizations.of(
                                  context,
                                ).editNamed(categoryKey),
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => openSectionEditor(
                                  context: context,
                                  ref: ref,
                                  filePath: note.filePath,
                                  heading: categoryKey,
                                  note: SchemaNoteKind.placeList,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16),
                          if (isEmpty)
                            Text(
                              AppLocalizations.of(context).blockEmpty,
                              style: TextStyle(color: Colors.grey),
                            )
                          else
                            VaultMarkdownBlock(
                              data: categoryValue,
                              sourcePath: note.filePath,
                            ),
                        ],
                      ),
                    ),
                  );
                }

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
                          ? '${option.label(AppLocalizations.of(context))} ($missingCount)'
                          : option.label(AppLocalizations.of(context)),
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
              label: Text(AppLocalizations.of(context).placesFillCoordinates),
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
                AppLocalizations.of(context).budgetTotal(
                  '${formatAmount(summary.total)}$suffix',
                  '${formatAmount(summary.reservedTotal)}$suffix',
                  '${formatAmount(summary.unreservedTotal)}$suffix',
                ),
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

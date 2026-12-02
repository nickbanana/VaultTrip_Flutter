import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/utils/number_format.dart';
import 'package:vault_trip/widgets/map/location_map_widget.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';

class LocationItemDetailScreen extends StatelessWidget {
  final PlaceItemView item;

  /// 景點所在筆記的路徑，用於解析內部連結
  final String? sourcePath;
  const LocationItemDetailScreen({
    super.key,
    required this.item,
    this.sourcePath,
  });

  @override
  Widget build(BuildContext context) {
    final name = item.name ?? '無名稱';
    // 取得所有 key 來動態顯示
    final itemData = item.data;
    final keys = itemData.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
      ),
      body: Column(
        children: [
          // 地圖區域 - 固定在頂部
          LocationItemMapWidget(
            item: item,
            height: 250,
          ),
          // 可滾動的內容區域
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16.0),
              children: keys.map((key) {
                final value = itemData[key];
                if (value == null || value.toString().trim().isEmpty) {
                  return const SizedBox.shrink();
                }
                // 核取方塊欄位：方框內的 x 是資料，顯示成勾選圖示
                final isCheckbox = item.schema.fields.any(
                  (f) => f.type == FieldType.checkbox && f.keys.contains(key),
                );
                if (isCheckbox) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_box,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          key,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  );
                }
                // 數字欄位：附上 schema 設定的單位（單位不寫入檔案）
                final unit = item.schema.fields
                    .where((f) => f.type == FieldType.number && f.keys.contains(key))
                    .map((f) => f.unit)
                    .firstOrNull;
                final isNumber = item.schema.fields.any(
                  (f) => f.type == FieldType.number && f.keys.contains(key),
                );
                final shown = isNumber
                    ? formatThousands(value.toString())
                    : value.toString();
                final text = unit == null ? shown : '$shown $unit';
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        key,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 4),
                      // 這裡我們也用 MarkdownBody 來渲染，以便未來支援連結等
                      VaultMarkdownBlock(
                        data: text,
                        sourcePath: sourcePath,
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
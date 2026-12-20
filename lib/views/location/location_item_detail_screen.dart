import 'package:vault_trip/widgets/location/place_shopping_box.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/schema/place_patcher.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/utils/number_format.dart';
import 'package:vault_trip/widgets/map/location_map_widget.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';

class LocationItemDetailScreen extends ConsumerStatefulWidget {
  final PlaceItemView item;

  /// 景點所在筆記的路徑，用於解析內部連結
  final String? sourcePath;

  /// 景點所在區塊；有值（且有 [sourcePath]）才能編輯與刪除
  final String? section;

  /// 同區塊中解析結果相同的景點裡，這是第幾個
  final int occurrence;

  const LocationItemDetailScreen({
    super.key,
    required this.item,
    this.sourcePath,
    this.section,
    this.occurrence = 0,
  });

  @override
  ConsumerState<LocationItemDetailScreen> createState() =>
      _LocationItemDetailScreenState();
}

class _LocationItemDetailScreenState
    extends ConsumerState<LocationItemDetailScreen> {
  bool _busy = false;

  void _showMessage(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// 在最新的檔案內容裡定位這個景點後執行 [action]；執行中不接受第二次
  Future<void> _withPlace(
    String failure,
    Future<void> Function(
      VaultStorage storage,
      VaultSchema schema,
      String content,
      PlaceRef place,
    )
    action,
  ) async {
    if (_busy) return;
    _busy = true;
    try {
      final schema = ref.read(activeSchemaProvider)!;
      final storage = await ref.read(vaultStorageProvider.future);
      final content = await storage.readString(widget.sourcePath!);
      if (!mounted) return;
      final place = locatePlace(
        content: content,
        schema: schema,
        section: widget.section!,
        data: widget.item.data,
        occurrence: widget.occurrence,
      );
      if (place == null) throw const PlaceNotFoundException();
      await action(storage, schema, content, place);
    } on PlaceNotFoundException {
      if (mounted) _showMessage(placeNotEditableMessage);
    } on VaultEditConflict {
      if (mounted) _showMessage('檔案剛被修改，請再試一次');
    } catch (e) {
      if (mounted) _showMessage('$failure：$e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _edit() =>
      _withPlace('無法讀取', (storage, schema, content, place) async {
        final path = widget.sourcePath!;
        final note =
            SchemaParser(schema).parse(filePath: path, content: content)
                as LocationNote;
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => AddPlaceScreen(note: note, editing: place),
          ),
        );
        // 畫面上的資料已經過時，回清單
        if (saved == true && mounted) Navigator.of(context).pop();
      });

  Future<void> _delete() =>
      _withPlace('無法刪除', (storage, schema, content, place) async {
        final name = widget.item.name ?? '無名稱';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text('刪除「$name」？'),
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
        if (confirmed != true || !mounted) return;
        final notes = ref.read(parsedNotesProvider.notifier);
        await removePlace(
          storage: storage,
          path: widget.sourcePath!,
          schema: schema,
          ref: place,
        );
        try {
          await notes.updateNotes();
        } catch (e) {
          debugPrint('重新載入筆記失敗: $e');
        }
        if (!mounted) return;
        _showMessage('已刪除「$name」');
        Navigator.of(context).pop();
      });

  Future<void> _navigate(Uri uri) async {
    if (await openDirections(uri) || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('無法開啟 Google 地圖')));
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final sourcePath = widget.sourcePath;
    final canEdit = widget.section != null && sourcePath != null;
    final name = item.name ?? '無名稱';
    // 取得所有 key 來動態顯示
    final itemData = item.data;
    final keys = itemData.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          if (item.directionsUri case final uri?)
            IconButton(
              tooltip: '導航（大眾運輸）',
              icon: const Icon(Icons.directions_transit),
              onPressed: () => _navigate(uri),
            ),
          if (canEdit) ...[
            IconButton(
              tooltip: '編輯',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _edit,
            ),
            IconButton(
              tooltip: '刪除',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          // 地圖區域 - 固定在頂部
          LocationItemMapWidget(item: item, height: 250),
          // 可滾動的內容區域
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                if (sourcePath != null)
                  PlaceShoppingBox(filePath: sourcePath, placeName: name),
                ...keys.map((key) {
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
                      .where(
                        (f) =>
                            f.type == FieldType.number && f.keys.contains(key),
                      )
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
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        // 這裡我們也用 MarkdownBody 來渲染，以便未來支援連結等
                        VaultMarkdownBlock(data: text, sourcePath: sourcePath),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

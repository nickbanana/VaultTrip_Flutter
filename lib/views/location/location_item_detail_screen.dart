import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/widgets/location/place_shopping_box.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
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
import 'package:vault_trip/l10n/app_localizations.dart';

class LocationItemDetailScreen extends ConsumerStatefulWidget {
  final PlaceItemView item;

  /// 景點所在筆記的路徑，用於解析內部連結
  final String sourcePath;

  /// 景點所在區塊
  final String section;

  /// 同區塊中解析結果相同的景點裡，這是第幾個
  final int occurrence;

  const LocationItemDetailScreen({
    super.key,
    required this.item,
    required this.sourcePath,
    required this.section,
    required this.occurrence,
  });

  @override
  ConsumerState<LocationItemDetailScreen> createState() =>
      _LocationItemDetailScreenState();
}

class _LocationItemDetailScreenState
    extends ConsumerState<LocationItemDetailScreen> {
  bool _busy = false;

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context).showMessage(message);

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
      final content = await storage.readString(widget.sourcePath);
      if (!mounted) return;
      final place = locatePlace(
        content: content,
        schema: schema,
        section: widget.section,
        data: widget.item.data,
        occurrence: widget.occurrence,
      );
      if (place == null) throw const PlaceNotFoundException();
      await action(storage, schema, content, place);
    } on PlaceNotFoundException catch (e) {
      recordError(e);
      if (mounted) _showMessage(placeNotEditableMessage);
    } on VaultEditConflict catch (e) {
      recordError(e);
      if (mounted) _showMessage(AppLocalizations.of(context).coordsFileChanged);
    } catch (e) {
      recordError(e);
      if (mounted) _showMessage('$failure：$e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _edit() => _withPlace(AppLocalizations.of(context).cantRead, (
    storage,
    schema,
    content,
    place,
  ) async {
    final path = widget.sourcePath;
    final note =
        SchemaParser(schema).parse(filePath: path, content: content)
            as LocationNote;
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddPlaceScreen(note: note, editing: place),
      ),
    );
    // 畫面上的資料已經過時，回清單
    if (saved == true && mounted) Navigator.of(context).pop();
  });

  Future<void> _delete() => _withPlace(
    AppLocalizations.of(context).dayDeleteFailed,
    (storage, schema, content, place) async {
      final name = widget.item.name ?? AppLocalizations.of(context).placeNoName;
      final confirmed = await confirmDialog(
        context,
        title: AppLocalizations.of(context).placeDeleteQuestion(name),
        confirmLabel: AppLocalizations.of(context).commonDelete,
      );
      if (!confirmed || !mounted) return;
      final notes = ref.read(parsedNotesProvider.notifier);
      await removePlace(
        storage: storage,
        path: widget.sourcePath,
        schema: schema,
        ref: place,
      );
      await notes.updateAfterWrite();
      if (!mounted) return;
      _showMessage(AppLocalizations.of(context).dayDeleted(name));
      Navigator.of(context).pop();
    },
  );

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final sourcePath = widget.sourcePath;
    final name = item.name ?? AppLocalizations.of(context).placeNoName;
    final itemData = item.data;
    final keys = itemData.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          if (item.directionsUri case final uri?)
            IconButton(
              tooltip: AppLocalizations.of(context).navigateTransit,
              icon: const Icon(Icons.directions_transit),
              onPressed: () => openDirectionsOrTell(context, uri),
            ),
          IconButton(
            tooltip: AppLocalizations.of(context).commonEdit,
            icon: const Icon(Icons.edit_outlined),
            onPressed: _edit,
          ),
          IconButton(
            tooltip: AppLocalizations.of(context).commonDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: _delete,
          ),
        ],
      ),
      body: Column(
        children: [
          LocationItemMapWidget(item: item),
          // 可滾動的內容區域
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16.0),
              children: [
                // 標題列已經有三個按鈕，放不下；沒有名稱就要不到這個景點
                if (item.name case final placeName?
                    when placeName.trim().isNotEmpty)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const Key('place-ai'),
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: Text(AppLocalizations.of(context).exportMenuAi),
                      onPressed: () => AiProvideScreen.open(context, [
                        AiPlace(aiNoteName(sourcePath), placeName.trim()),
                      ]),
                    ),
                  ),
                PlaceShoppingBox(filePath: sourcePath, placeName: name),
                ...keys.map((key) {
                  final value = itemData[key];
                  if (value == null || value.toString().trim().isEmpty) {
                    return const SizedBox.shrink();
                  }
                  // 核取方塊欄位：方框內的 x 是資料，顯示成勾選圖示
                  final field = item.schema.fields
                      .where((f) => f.keys.contains(key))
                      .firstOrNull;
                  if (field?.type == FieldType.checkbox) {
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
                  final isNumber = field?.type == FieldType.number;
                  final unit = isNumber ? field?.unit : null;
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

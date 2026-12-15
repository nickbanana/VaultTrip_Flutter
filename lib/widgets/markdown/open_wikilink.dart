import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';

/// 景點連結的 subpath（`#淺草寺`）指到的景點名稱；沒有指到則為 null
String? placeFocusName(String subpath) => subpath
    .split('#')
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty)
    .lastOrNull;

/// 開啟內部連結的目標筆記；找不到時提示使用者
Future<void> openWikiLink(
  BuildContext context,
  WikiLinkTarget target, {
  required String? sourcePath,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);

  String? path;
  try {
    final index = await container
        .read(wikiLinkIndexProvider.future)
        .timeout(_loadTimeout);
    path = index.resolve(target.path, sourcePath: sourcePath);
  } catch (e) {
    debugPrint('建立連結索引失敗: $e');
  }
  if (!context.mounted) return;

  if (path == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('找不到筆記：${target.displayText}')));
    return;
  }

  ParsedNote? note;
  try {
    note = await container
        .read(noteByPathProvider(path).future)
        .timeout(_loadTimeout);
  } catch (e) {
    // 解析失敗時仍可用一般筆記檢視頁開啟
    debugPrint('取得已解析筆記失敗: $e');
  }
  if (!context.mounted) return;

  final filePath = path;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => switch (note) {
        ItineraryNote note => ItineraryDetailScreen(note: note),
        LocationNote note => LocationDetailScreen(
          note: note,
          // `[[景點-東京#淺草寺]]`：地圖對準最後一段指到的景點
          focusName: placeFocusName(target.subpath),
        ),
        _ => NoteViewerScreen(filePath: filePath, subpath: target.subpath),
      },
    ),
  );
}

/// Riverpod 會自動重試失敗的 provider，期間 future 不會結束，因此設定等待上限
const _loadTimeout = Duration(seconds: 10);

/// 景點連結（`[[景點-東京#淺草寺]]`）指到的景點，用 Google 地圖開導航。
///
/// 找不到景點、或景點沒有座標與名稱可用時，用提示告知。
Future<void> openPlaceDirections(
  BuildContext context,
  WikiLinkTarget target, {
  required String? sourcePath,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final messenger = ScaffoldMessenger.of(context);
  void tell(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Uri? uri;
  try {
    final index = await container
        .read(wikiLinkIndexProvider.future)
        .timeout(_loadTimeout);
    final path = index.resolve(target.path, sourcePath: sourcePath);
    final note = path == null
        ? null
        : await container
              .read(noteByPathProvider(path).future)
              .timeout(_loadTimeout);
    final schema = container.read(activeSchemaProvider);
    final name = placeFocusName(target.subpath);
    if (note is LocationNote && schema != null && name != null) {
      for (final value in note.data.values.whereType<List>()) {
        for (final data in value.whereType<Map<String, dynamic>>()) {
          final view = PlaceItemView(schema.placeItem, data);
          if (view.name?.trim() == name) {
            uri = view.directionsUri;
            break;
          }
        }
        if (uri != null) break;
      }
    }
  } catch (e) {
    debugPrint('取得景點失敗: $e');
  }
  if (uri == null) {
    tell('找不到「${target.displayText}」的景點資料');
  } else if (!await openDirections(uri)) {
    tell('無法開啟 Google 地圖');
  }
}

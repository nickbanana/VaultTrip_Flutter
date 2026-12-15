import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/schema/place_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/location/map_picker_screen.dart';

/// 把 [point] 寫進 [target] 的座標欄位（只改這兩個欄位，其他字元原樣保留）。
/// 在最新的檔案內容裡重新定位景點；找不到時丟 [PlaceNotFoundException]，
/// 檔案剛被別的程式改過時丟 [VaultEditConflict]。
Future<void> saveCoordinates(
  WidgetRef ref,
  ListedPlace target,
  LatLng point,
) async {
  final schema = ref.read(activeSchemaProvider)!;
  final keys = schema.placeItem.roles[ItemRole.coordinates];
  if (keys == null || keys.length < 2) {
    throw const PlaceInsertException('這份 schema 沒有經緯度欄位，無法寫入座標');
  }
  final storage = await ref.read(vaultStorageProvider.future);
  final notes = ref.read(parsedNotesProvider.notifier);
  final content = await storage.readString(target.filePath);
  final place = locatePlace(
    content: content,
    schema: schema,
    section: target.section,
    data: target.data,
    occurrence: target.occurrence,
  );
  if (place == null) throw const PlaceNotFoundException();
  await editPlace(
    storage: storage,
    path: target.filePath,
    schema: schema,
    ref: place,
    changes: {
      keys[0]: point.latitude.toStringAsFixed(7),
      keys[1]: point.longitude.toStringAsFixed(7),
    },
  );
  try {
    await notes.updateNotes();
  } catch (e) {
    debugPrint('重新載入筆記失敗: $e');
  }
}

/// 開地圖讓使用者替 [target] 選點，選了就寫回筆記；回傳有沒有寫入。
/// [fallbackCenter] 是還沒有座標時地圖的起點（例如同一份清單裡別的景點）。
Future<bool> pickAndSaveCoordinates(
  BuildContext context,
  WidgetRef ref,
  ListedPlace target, {
  LatLng? fallbackCenter,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final picked = await Navigator.of(context).push<LatLng>(
    MaterialPageRoute(
      builder: (_) => MapPickerScreen(fallbackCenter: fallbackCenter),
    ),
  );
  if (picked == null) return false;
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  try {
    await saveCoordinates(ref, target, picked);
    say('已把座標寫進「${target.name}」');
    return true;
  } on PlaceNotFoundException {
    say('這個景點剛被改過，請回清單重新整理後再試');
  } on VaultEditConflict {
    say('檔案剛被修改，請再試一次');
  } catch (e) {
    say('無法寫入座標：$e');
  }
  return false;
}

/// [targets] 裡第一個有座標的景點，當作選點地圖的起點
LatLng? firstPointCenter(Iterable<ListedPlace> targets) {
  for (final t in targets) {
    final p = t.point;
    if (p != null) return LatLng(p.latitude, p.longitude);
  }
  return null;
}

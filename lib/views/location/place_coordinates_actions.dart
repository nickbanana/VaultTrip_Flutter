import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/widgets/common/messages.dart';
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
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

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
    throw PlaceInsertException(activeL10n.errNoLatLngField);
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
  await notes.updateAfterWrite();
}

/// 開地圖讓使用者替 [target] 選點，選了就寫回筆記。
/// [fallbackCenter] 是還沒有座標時地圖的起點（例如同一份清單裡別的景點）。
Future<void> pickAndSaveCoordinates(
  BuildContext context,
  WidgetRef ref,
  ListedPlace target, {
  LatLng? fallbackCenter,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final picked = await Navigator.of(context, rootNavigator: true).push<LatLng>(
    MaterialPageRoute(
      builder: (_) => MapPickerScreen(
        fallbackCenter: fallbackCenter,
        placeName: target.name,
      ),
    ),
  );
  if (picked == null) return;
  void say(String message) => messenger.showMessage(message);
  try {
    await saveCoordinates(ref, target, picked);
    say(l10n.coordsSaved(target.name));
  } on PlaceNotFoundException catch (e) {
    recordError(e);
    say(l10n.coordsPlaceChanged);
  } on VaultEditConflict catch (e) {
    recordError(e);
    say(l10n.coordsFileChanged);
  } catch (e) {
    recordError(e);
    say(l10n.coordsSaveFailed(e));
  }
}

/// [targets] 裡第一個有座標的景點，當作選點地圖的起點
LatLng? firstPointCenter(Iterable<ListedPlace> targets) {
  for (final t in targets) {
    final p = t.point;
    if (p != null) return LatLng(p.latitude, p.longitude);
  }
  return null;
}

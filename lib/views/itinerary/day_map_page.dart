import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/day_plan_selection_provider.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/place_lookup_provider.dart';
import 'package:vault_trip/services/itinerary/day_hotels.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/day_route.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';
import 'package:vault_trip/widgets/itinerary/day_closed_box.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';

LatLng? latLngOf(ListedPlace place) {
  final point = place.point;
  return point == null ? null : LatLng(point.latitude, point.longitude);
}

/// 「地圖」檢視的一天：畫面上看到的內容（有方案時是選到的方案）與它的站
class DayMapData {
  /// 檔案裡這一天的內容
  final DayBody full;

  /// 時間軸畫的內容；[route] 的 block index 指的是這一份
  final DayBody body;
  final DayRoute route;

  const DayMapData._(this.full, this.body, this.route);

  /// [planKey] 是 [dayPlanSelectionProvider] 用的 key
  factory DayMapData.of(
    WidgetRef ref, {
    required String content,
    required String planKey,
    required String sourcePath,
    DayHotels hotels = noHotels,
  }) {
    final full = DayBody.parse(content);
    final plans = full.plansOf();
    var body = full;
    var headings = const <String>[];
    if (plans != null) {
      final (:plan, :sub) = selectedDayPlan(
        plans,
        ref.watch(dayPlanSelectionProvider),
        planKey,
      );
      body = full.planView(plan, sub: sub).body;
      headings = [plan.title, ?sub?.title];
    }
    final places = ref.watch(tripPlacesProvider);
    return DayMapData._(
      full,
      body,
      places == null
          ? const DayRoute(stops: [], loose: [], placesByBlock: {})
          : buildDayRoute(
              body: body,
              lookup: places.lookup,
              sourcePath: sourcePath,
              headings: headings,
              hotels: hotels,
            ),
    );
  }

  /// 項目在地圖上的點
  List<LatLng> pointsOf(int blockIndex) => [
    for (final p in route.placesByBlock[blockIndex] ?? const <ListedPlace>[])
      ?latLngOf(p),
  ];
}

/// 「地圖」檢視下半的一頁：公休提醒、方案切換與時間軸。
/// 整頁都建立（不是延遲建立的清單），才捲得到還沒露出來的項目。
class DayMapPage extends StatelessWidget {
  final DayItemActions actions;
  final DayMapData data;
  final DateTime? date;
  final double hourHeight;
  final TimelineMapLink link;

  const DayMapPage({
    super.key,
    required this.actions,
    required this.data,
    required this.date,
    required this.hourHeight,
    required this.link,
  });

  @override
  Widget build(BuildContext context) {
    final content = data.full.toText();
    final plans = data.full.plansOf();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (date case final date?) DayClosedBox(body: data.body, date: date),
          if (plans != null)
            actions.buildPlans(
              context,
              data.full,
              plans,
              hourHeight: hourHeight,
              view: DayViewMode.map,
              mapLinkOf: (_) => link,
            )
          else if (data.full.blocks.isNotEmpty)
            actions.buildContent(
              context,
              content,
              hourHeight: hourHeight,
              view: DayViewMode.map,
              mapLink: link,
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                AppLocalizations.of(context).dayNoItems,
                key: const Key('day-empty'),
              ),
            ),
        ],
      ),
    );
  }
}

/// 開 [place] 的景點詳情（整份清單，地圖對準它）
void openListedPlace(BuildContext context, WidgetRef ref, ListedPlace place) {
  final note =
      (ref.read(parsedNotesProvider).value?.notes ?? const <ParsedNote>[])
          .whereType<LocationNote>()
          .where((n) => n.filePath == place.filePath)
          .firstOrNull;
  if (note == null) return;
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LocationDetailScreen(note: note, focusName: place.name),
    ),
  );
}

/// 點還沒排的景點：看詳情，或加進當天
Future<void> showUnscheduledPlaceSheet(
  BuildContext context, {
  required String name,
  required VoidCallback onDetails,
  required VoidCallback onAdd,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (sheet) {
    final l10n = AppLocalizations.of(context);
    void choose(VoidCallback action) {
      Navigator.of(sheet).pop();
      action();
    }

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(name), subtitle: Text(l10n.mapNotScheduled)),
          ListTile(
            key: const Key('unscheduled-details'),
            leading: const Icon(Icons.place_outlined),
            title: Text(l10n.mapPlaceDetails),
            onTap: () => choose(onDetails),
          ),
          ListTile(
            key: const Key('unscheduled-add'),
            leading: const Icon(Icons.add),
            title: Text(l10n.mapAddToDay),
            onTap: () => choose(onAdd),
          ),
        ],
      ),
    );
  },
);

/// 列出當天沒有座標的景點，可以逐個在地圖上選點補上
Future<void> showMissingPlacesSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<ListedPlace> places,
  required VaultSchema schema,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    child: ListView(
      shrinkWrap: true,
      children: [
        for (final place in places)
          ListTile(
            leading: const Icon(Icons.location_off_outlined),
            title: Text(place.name),
            subtitle: Text(AppLocalizations.of(context).placeNoCoords),
            trailing: canWriteCoordinates(schema)
                ? TextButton.icon(
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: Text(AppLocalizations.of(context).mapPickPoint),
                    onPressed: () {
                      Navigator.of(sheet).pop();
                      pickAndSaveCoordinates(
                        context,
                        ref,
                        place,
                        fallbackCenter: firstPointCenter(
                          (ref.read(tripPlacesProvider)?.all ?? const []).where(
                            (p) => p.filePath == place.filePath,
                          ),
                        ),
                      );
                    },
                  )
                : null,
          ),
      ],
    ),
  ),
);

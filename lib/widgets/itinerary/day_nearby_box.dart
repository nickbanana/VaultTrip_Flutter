import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_nearby_on_map_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/nearby_places.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 單日頁的「這附近還有」：當天景點一公里內、還沒排進任何一天的景點，
/// 點「加入」就把它加進這一天。距離是直線距離，只用景點現有的座標；
/// 當天沒有景點、或附近沒有就整塊不顯示。
class DayNearbyBox extends ConsumerWidget {
  /// 要看的單日內容（有方案時已採用的方案）
  final DayBody body;

  /// 按「加入」：參數是要寫進這一天的 wikilink
  final void Function(String wikilink) onAdd;

  /// 這一天的 key（和 [DayMapBox] 同一個）；展開時當天地圖會標出這些景點
  final String dayKey;

  /// 最多列幾個
  static const maxShown = 8;

  const DayNearbyBox({
    super.key,
    required this.body,
    required this.onAdd,
    required this.dayKey,
  });

  String _distance(double meters) => meters < 100
      ? activeL10n.distanceUnder100
      : meters < 1000
      ? activeL10n.distanceAboutM((meters / 10).round() * 10)
      : activeL10n.distanceAboutKm((meters / 1000).toStringAsFixed(1));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final index = ref.watch(wikiLinkIndexProvider).value;
    if (schema == null || notes == null || index == null) {
      return const SizedBox.shrink();
    }
    final dayPlaces = placesOnDay(
      body: body,
      notes: notes,
      schema: schema,
      index: index,
    );
    final nearby = nearbyPlaces(
      dayPlaces: dayPlaces,
      notes: notes,
      schema: schema,
      index: index,
    );
    if (nearby.isEmpty) return const SizedBox.shrink();
    final shown = nearby.take(maxShown).toList();
    return Card(
      key: const Key('day-nearby-box'),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('day-nearby-tile'),
        initiallyExpanded: ref.watch(dayNearbyOnMapProvider).contains(dayKey),
        onExpansionChanged: (open) =>
            ref.read(dayNearbyOnMapProvider.notifier).set(dayKey, open),
        leading: const Icon(Icons.near_me_outlined),
        title: Text(AppLocalizations.of(context).nearbyTitle(nearby.length)),
        subtitle: Text(AppLocalizations.of(context).nearbyHelp),
        shape: const Border(),
        collapsedShape: const Border(),
        children: [
          for (final n in shown)
            ListTile(
              key: Key('day-nearby-${n.place.name}'),
              dense: true,
              title: Text(n.place.name),
              subtitle: Text(
                AppLocalizations.of(
                  context,
                ).nearbyFrom(n.nearName, _distance(n.meters)),
              ),
              trailing: TextButton.icon(
                key: Key('day-nearby-add-${n.place.name}'),
                icon: const Icon(Icons.add),
                label: Text(AppLocalizations.of(context).commonAdd),
                onPressed: () => onAdd(n.wikilink),
              ),
            ),
        ],
      ),
    );
  }
}

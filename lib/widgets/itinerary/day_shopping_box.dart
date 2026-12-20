import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';

/// 單日頁的「這天會經過、有要買的」：當天引用的景點裡，有還沒買的代購項目（地點連到該景點）。
/// 沒有就不顯示；點了進代購清單。
class DayShoppingBox extends ConsumerWidget {
  final DayBody body;

  const DayShoppingBox({super.key, required this.body});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final index = ref.watch(wikiLinkIndexProvider).value;
    if (schema == null || notes == null || index == null) {
      return const SizedBox.shrink();
    }
    final places = placesOnDay(
      body: body,
      notes: notes,
      schema: schema,
      index: index,
    );
    final found = shoppingOnRoute(
      collectShopping(notes, schema),
      places: [for (final p in places) (filePath: p.filePath, name: p.name)],
      index: index,
    );
    if (found.isEmpty) return const SizedBox.shrink();
    return Card(
      key: const Key('day-shopping'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => openShoppingList(context),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.shopping_basket_outlined, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    '這天會經過、有要買的（${found.length}）',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              for (final f in found)
                Text(
                  [
                    f.shopping.item.name,
                    if (f.shopping.item.quantity != 1)
                      '×${f.shopping.item.quantity}',
                    if (f.shopping.item.client != null)
                      '（${f.shopping.item.client}）',
                    '・${f.placeName}',
                  ].join(' '),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

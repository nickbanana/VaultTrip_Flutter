import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/widgets/itinerary/shopping_line.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 景點詳情頁的「要買的代購」：地點連到這個景點、還沒買的代購項目。沒有就不顯示。
class PlaceShoppingBox extends ConsumerWidget {
  /// 景點所在的景點清單筆記路徑
  final String filePath;

  /// 景點名稱
  final String placeName;

  const PlaceShoppingBox({
    super.key,
    required this.filePath,
    required this.placeName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final index = ref.watch(wikiLinkIndexProvider).value;
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    if (schema == null || index == null || notes == null) {
      return const SizedBox.shrink();
    }
    final items = shoppingAtPlace(
      collectShopping(notes, schema),
      filePath: filePath,
      placeName: placeName,
      index: index,
    ).where((s) => s.item.hasCheckbox && !s.item.done).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      key: const Key('place-shopping'),
      margin: const EdgeInsets.symmetric(vertical: 8),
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
                    AppLocalizations.of(
                      context,
                    ).placeShoppingTitle(items.length),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              for (final s in items)
                ShoppingLine(item: s.item, sourcePath: s.note.filePath),
            ],
          ),
        ),
      ),
    );
  }
}

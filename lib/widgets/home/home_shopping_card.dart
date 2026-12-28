import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 首頁的代購卡片：已買幾項、還剩幾項，點了進代購清單。沒有代購項目就不顯示。
class HomeShoppingCard extends StatelessWidget {
  final List<ParsedNote> notes;
  final VaultSchema schema;

  const HomeShoppingCard({
    super.key,
    required this.notes,
    required this.schema,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final s in collectShopping(notes, schema))
        if (s.item.hasCheckbox) s.item,
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    final bought = items.where((i) => i.done).length;
    final left = items.length - bought;
    return Card(
      key: const Key('home-shopping'),
      child: ListTile(
        leading: const Icon(Icons.shopping_basket_outlined),
        title: Text(AppLocalizations.of(context).navShopping),
        subtitle: Text(
          left == 0
              ? AppLocalizations.of(context).homeShoppingAllBought(items.length)
              : AppLocalizations.of(
                  context,
                ).homeShoppingLeft(left, bought, items.length),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openShoppingList(context),
      ),
    );
  }
}

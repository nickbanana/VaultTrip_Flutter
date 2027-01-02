import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/itinerary/shopping_summary.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/views/itinerary/shopping_actions.dart';
import 'package:vault_trip/views/itinerary/shopping_settlement_screen.dart';
import 'package:vault_trip/widgets/markdown/open_wikilink.dart';
import 'package:vault_trip/widgets/common/app_image.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 開啟代購清單。整個旅途共用一份：獨立的代購清單筆記，加上行程筆記裡舊寫法的代購區塊
void openShoppingList(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ShoppingListScreen()));
}

/// 代購清單：依委託人、地點、日期或狀態分組，勾選已買，顯示預算與應收
class ShoppingListScreen extends ConsumerStatefulWidget {
  const ShoppingListScreen({super.key});

  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  ShoppingGrouping _grouping = ShoppingGrouping.client;
  ShoppingFilter _filter = ShoppingFilter.all;

  /// 這一組可以結算（依委託人分組、有人委託、有已買的）就回傳開結算畫面的動作
  VoidCallback? _settle(ShoppingGroup group) {
    final first = group.items.first;
    final client = first.client;
    if (_grouping != ShoppingGrouping.client ||
        client == null ||
        !first.hasCheckbox ||
        group.boughtCount == 0) {
      return null;
    }
    return () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShoppingSettlementScreen(client: client),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    final heading = schema?.itinerary.shoppingHeading;
    final unit = (schema?.dayItem.expenses ?? ExpenseSchema.defaults).unit;
    final notes = ref.watch(parsedNotesProvider).value?.notes ?? const [];
    final all = schema == null
        ? const <NoteShopping>[]
        : collectShopping(notes, schema);
    final items = [for (final s in all) s.item];
    // 畫面上的項目對回它所在的筆記（項目沒有自訂相等，用同一個物件對應）
    final sourceOf = Map<ShoppingItem, NoteShopping>.identity()
      ..addEntries([for (final s in all) MapEntry(s.item, s)]);
    final standalone = schema == null
        ? const <GenericNote>[]
        : shoppingNotes(notes, schema);

    final roster = clientRosterOf(notes);
    final clients = clientChoices(roster, items);
    final actions = schema == null
        ? null
        : ShoppingActions(ref: ref, schema: schema);

    final summary = ShoppingSummary.of(items.where((i) => i.hasCheckbox));
    final groups = groupShopping(items, _grouping, filter: _filter);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).navShopping),
        actions: [
          if (actions != null && findMovableShopping(all).isNotEmpty)
            IconButton(
              key: const Key('shopping-migrate'),
              tooltip: AppLocalizations.of(context).shoppingMoveFromItinerary,
              icon: Icon(Icons.drive_file_move_outlined),
              onPressed: () => actions.migrate(
                context,
                findMovableShopping(all),
                standalonePath: standalone.firstOrNull?.filePath,
              ),
            ),
        ],
      ),
      floatingActionButton: actions == null || heading == null
          ? null
          : FloatingActionButton.extended(
              key: Key('shopping-add'),
              onPressed: () => actions.add(
                context,
                clients,
                roster,
                standalonePath: standalone.firstOrNull?.filePath,
              ),
              icon: Icon(Icons.add),
              label: Text(AppLocalizations.of(context).commonNew),
            ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 88),
        children: [
          _SummaryCard(summary: summary, unit: unit),
          SizedBox(height: 8),
          SegmentedButton<ShoppingGrouping>(
            key: Key('shopping-grouping'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: ShoppingGrouping.client,
                label: Text(AppLocalizations.of(context).shoppingByClient),
              ),
              ButtonSegment(
                value: ShoppingGrouping.place,
                label: Text(AppLocalizations.of(context).shoppingByPlace),
              ),
              ButtonSegment(
                value: ShoppingGrouping.date,
                label: Text(AppLocalizations.of(context).shoppingByDate),
              ),
              ButtonSegment(
                value: ShoppingGrouping.status,
                label: Text(AppLocalizations.of(context).shoppingUnboughtFirst),
              ),
            ],
            selected: {_grouping},
            onSelectionChanged: (s) => setState(() => _grouping = s.first),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final (f, label) in [
                (ShoppingFilter.all, AppLocalizations.of(context).commonAll),
                (
                  ShoppingFilter.todo,
                  AppLocalizations.of(context).shoppingUnbought,
                ),
                (
                  ShoppingFilter.bought,
                  AppLocalizations.of(context).shoppingBought,
                ),
                (
                  ShoppingFilter.unreceived,
                  AppLocalizations.of(context).shoppingUnreceived,
                ),
              ])
                ChoiceChip(
                  key: Key('shopping-filter-${f.name}'),
                  label: Text(label),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ],
          ),
          if (heading == null)
            Padding(
              padding: EdgeInsets.all(24),
              child: Text(AppLocalizations.of(context).shoppingNoSection),
            )
          else if (groups.isEmpty)
            Padding(
              padding: EdgeInsets.all(24),
              child: Text(AppLocalizations.of(context).shoppingNoMatches),
            ),
          for (final g in groups) ...[
            _GroupHeader(
              group: g,
              unit: unit,
              showMoney: _grouping == ShoppingGrouping.client,
              onSettle: _settle(g),
            ),
            for (final item in g.items)
              _ItemTile(
                item: item,
                sourcePath: sourceOf[item]!.note.filePath,
                unit: unit,
                onToggle: actions == null
                    ? null
                    : (v) => actions.toggleDone(
                        context,
                        sourceOf[item]!.note.filePath,
                        item,
                        v,
                      ),
                onToggleReceived: actions == null
                    ? null
                    : (v) => actions.toggleReceived(
                        context,
                        sourceOf[item]!.note.filePath,
                        item,
                        v,
                      ),
                onOpenPlace: item.placeLinks.isEmpty
                    ? null
                    : () => _openPlace(
                        context,
                        item,
                        sourceOf[item]!.note.filePath,
                      ),
                onEdit: actions == null
                    ? null
                    : () => actions.edit(
                        context,
                        sourceOf[item]!.note.filePath,
                        item,
                        clients,
                        roster,
                      ),
              ),
          ],
        ],
      ),
    );
  }
}

/// 開啟代購的景點：只有一個景點直接開；有多個候選時先跳出清單讓使用者選
Future<void> _openPlace(
  BuildContext context,
  ShoppingItem item,
  String sourcePath,
) async {
  final links = item.placeLinks;
  var link = links.first;
  if (links.length > 1) {
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final l in links)
              ListTile(
                key: Key('shopping-place-option-${placeLinkLabel(l)}'),
                leading: const Icon(Icons.place_outlined),
                title: Text(placeLinkLabel(l)),
                onTap: () => Navigator.pop(ctx, l),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    link = picked;
  }
  openWikiLink(context, parseLinktext(link), sourcePath: sourcePath);
}

String _money(String unit, double v) => '${formatAmount(v)} $unit';

class _SummaryCard extends StatelessWidget {
  final ShoppingSummary summary;
  final String unit;
  const _SummaryCard({required this.summary, required this.unit});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            Text(
              AppLocalizations.of(
                context,
              ).shoppingBoughtOf(summary.bought, summary.total),
              key: const Key('shopping-summary-progress'),
            ),
            Text(
              AppLocalizations.of(
                context,
              ).shoppingBudgetTotal(_money(unit, summary.budget)),
            ),
            Text(
              AppLocalizations.of(
                context,
              ).shoppingReceivableAmount(_money(unit, summary.receivable)),
              key: const Key('shopping-summary-receivable'),
            ),
            Text(
              AppLocalizations.of(
                context,
              ).shoppingCollectedAmount(_money(unit, summary.collected)),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final ShoppingGroup group;
  final bool showMoney;
  final String unit;
  final VoidCallback? onSettle;
  const _GroupHeader({
    required this.group,
    required this.unit,
    required this.showMoney,
    required this.onSettle,
  });

  @override
  Widget build(BuildContext context) {
    final structured = group.items.where((i) => i.hasCheckbox).isNotEmpty;
    final stats = [
      if (structured)
        AppLocalizations.of(
          context,
        ).shoppingBoughtOf(group.boughtCount, group.items.length),
      if (showMoney && structured && group.receivable > 0)
        AppLocalizations.of(context).shoppingGroupMoney(
          _money(unit, group.receivable),
          _money(unit, group.collected),
        ),
    ].join('　');
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
      child: Row(
        children: [
          Text(
            group.title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              stats,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onSettle != null)
            TextButton(
              key: Key('shopping-settle-${group.title}'),
              onPressed: onSettle,
              child: Text(AppLocalizations.of(context).shoppingSettle),
            ),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  final ShoppingItem item;
  final String unit;
  final ValueChanged<bool>? onToggle;
  final ValueChanged<bool>? onToggleReceived;
  final VoidCallback? onEdit;
  final VoidCallback? onOpenPlace;

  /// 項目所在的筆記，找圖片用
  final String sourcePath;
  const _ItemTile({
    required this.item,
    required this.sourcePath,
    required this.unit,
    required this.onToggle,
    required this.onToggleReceived,
    required this.onEdit,
    required this.onOpenPlace,
  });

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = item.done
        ? const TextStyle(decoration: TextDecoration.lineThrough)
        : null;
    final l10n = AppLocalizations.of(context);
    final multi = item.quantity != 1;
    final paidTotal = item.paidTotal;
    final price = item.done && paidTotal != null
        ? item.paidSum != null
              ? l10n.shoppingPaidSumAmount(_money(unit, paidTotal))
              : multi
              ? l10n.shoppingPaidEach(
                  _money(unit, item.paid!),
                  _money(unit, paidTotal),
                )
              : l10n.shoppingPaidAmount(_money(unit, paidTotal))
        : item.budget != null
        ? multi
              ? l10n.shoppingBudgetEach(
                  _money(unit, item.budget!),
                  _money(unit, item.budgetTotal!),
                )
              : l10n.shoppingBudgetAmount(_money(unit, item.budget!))
        : null;
    final sub = [
      if (item.quantity != 1) '×${item.quantity}',
      ?price,
      if (item.client != null) item.client!,
      if (item.placeName != null) item.placeName!,
      if (item.date != null) formatDate(item.date!),
      ?item.remark,
    ].join('　');
    final state = item.hasCheckbox
        ? Checkbox(
            key: Key('shopping-check-${item.index}'),
            value: item.done,
            onChanged: onToggle == null ? null : (v) => onToggle!(v!),
          )
        : const Icon(Icons.shopping_basket_outlined);
    final actions = [
      if (item.done && item.client != null)
        IconButton(
          key: Key('shopping-received-${item.index}'),
          tooltip: item.received
              ? AppLocalizations.of(context).shoppingReceivedUndo
              : AppLocalizations.of(context).shoppingUnreceivedMark,
          icon: Icon(
            item.received ? Icons.paid : Icons.currency_exchange_outlined,
          ),
          onPressed: onToggleReceived == null
              ? null
              : () => onToggleReceived!(!item.received),
        ),
      if (onOpenPlace != null)
        IconButton(
          key: Key('shopping-place-${item.index}'),
          tooltip: item.placeLinks.length > 1
              ? AppLocalizations.of(context).shoppingPickCandidate
              : AppLocalizations.of(context).shoppingOpenPlace(item.placeName!),
          icon: const Icon(Icons.place_outlined),
          onPressed: onOpenPlace,
        ),
      if (item.urls.isNotEmpty)
        IconButton(
          key: Key('shopping-link-${item.index}'),
          tooltip: item.urls.first,
          icon: const Icon(Icons.link),
          onPressed: () => _open(item.urls.first),
        ),
    ];
    // 有縮圖的列，按鈕多時移到下面，品名才有位置
    final actionsBelow = item.images.isNotEmpty && actions.length > 1;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        key: Key('shopping-item-${item.index}'),
        leading: item.images.isEmpty
            ? state
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  state,
                  const SizedBox(width: 4),
                  ImageThumbnail(
                    key: Key('shopping-thumb-${item.index}'),
                    title: item.name,
                    images: [
                      for (final link in item.images)
                        VaultAppImage(link, sourcePath: sourcePath),
                    ],
                  ),
                ],
              ),
        title: Text(item.name, style: style),
        subtitle: sub.isEmpty && !actionsBelow
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sub.isNotEmpty) Text(sub),
                  if (actionsBelow) Wrap(children: actions),
                ],
              ),
        onTap: onEdit,
        trailing: actionsBelow
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: actions),
      ),
    );
  }
}

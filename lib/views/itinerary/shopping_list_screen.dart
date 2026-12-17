import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/shopping_summary.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/views/itinerary/shopping_actions.dart';

/// 開啟某份行程的代購清單
void openShoppingList(BuildContext context, ItineraryNote note) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ShoppingListScreen(note: note)),
  );
}

/// 代購清單：依委託人、地點或狀態分組，勾選已買，顯示預算與應收
class ShoppingListScreen extends ConsumerStatefulWidget {
  final ItineraryNote note;
  const ShoppingListScreen({super.key, required this.note});

  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  ShoppingGrouping _grouping = ShoppingGrouping.client;
  ShoppingFilter _filter = ShoppingFilter.all;

  @override
  Widget build(BuildContext context) {
    final latest = ref.watch(noteByPathProvider(widget.note.filePath)).value;
    final note = latest is ItineraryNote ? latest : widget.note;
    final schema = ref.watch(activeSchemaProvider);
    final heading = schema?.itinerary.shoppingHeading;
    final body = heading == null ? null : note.data[heading];
    final items = shoppingItemsOfSection(body is String ? body : null);

    final notes = ref.watch(parsedNotesProvider).value?.notes ?? const [];
    final roster = [
      for (final n in notes)
        if (n is GenericNote && n.filePath == clientRosterPath)
          ...parseClientRoster(n.rawContent),
    ];
    final clients = clientChoices(roster, items);
    final actions = schema == null
        ? null
        : ShoppingActions(ref: ref, note: note, schema: schema);

    final summary = ShoppingSummary.of(items.where((i) => i.hasCheckbox));
    final groups = groupShopping(items, _grouping, filter: _filter);

    return Scaffold(
      appBar: AppBar(title: const Text('代購清單')),
      floatingActionButton: actions == null || heading == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('shopping-add'),
              onPressed: () => actions.add(context, clients, roster),
              icon: const Icon(Icons.add),
              label: const Text('新增'),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
        children: [
          _SummaryCard(summary: summary),
          const SizedBox(height: 8),
          SegmentedButton<ShoppingGrouping>(
            key: const Key('shopping-grouping'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: ShoppingGrouping.client, label: Text('委託人')),
              ButtonSegment(value: ShoppingGrouping.place, label: Text('地點')),
              ButtonSegment(value: ShoppingGrouping.date, label: Text('日期')),
              ButtonSegment(
                value: ShoppingGrouping.status,
                label: Text('未買優先'),
              ),
            ],
            selected: {_grouping},
            onSelectionChanged: (s) => setState(() => _grouping = s.first),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final (f, label) in const [
                (ShoppingFilter.all, '全部'),
                (ShoppingFilter.todo, '未買'),
                (ShoppingFilter.bought, '已買'),
                (ShoppingFilter.unreceived, '未收款'),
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
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('這個 schema 沒有代購區塊。'),
            )
          else if (groups.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('沒有符合的代購項目。'),
            ),
          for (final g in groups) ...[
            _GroupHeader(
              group: g,
              showMoney: _grouping == ShoppingGrouping.client,
            ),
            for (final item in g.items)
              _ItemTile(
                item: item,
                onToggle: actions == null
                    ? null
                    : (v) => actions.toggleDone(context, item, v),
                onToggleReceived: actions == null
                    ? null
                    : (v) => actions.toggleReceived(context, item, v),
                onEdit: actions == null
                    ? null
                    : () => actions.edit(context, item, clients, roster),
              ),
          ],
        ],
      ),
    );
  }
}

String _yen(double v) => '¥${formatAmount(v)}';

class _SummaryCard extends StatelessWidget {
  final ShoppingSummary summary;
  const _SummaryCard({required this.summary});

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
              '已買 ${summary.bought}／${summary.total}',
              key: const Key('shopping-summary-progress'),
            ),
            Text('預算 ${_yen(summary.budget)}'),
            Text(
              '應收 ${_yen(summary.receivable)}',
              key: const Key('shopping-summary-receivable'),
            ),
            Text('已收 ${_yen(summary.collected)}'),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final ShoppingGroup group;
  final bool showMoney;
  const _GroupHeader({required this.group, required this.showMoney});

  @override
  Widget build(BuildContext context) {
    final structured = group.items.where((i) => i.hasCheckbox).isNotEmpty;
    final stats = [
      if (structured) '已買 ${group.boughtCount}／${group.items.length}',
      if (showMoney && structured && group.receivable > 0)
        '應收 ${_yen(group.receivable)}　已收 ${_yen(group.collected)}',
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
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  final ShoppingItem item;
  final ValueChanged<bool>? onToggle;
  final ValueChanged<bool>? onToggleReceived;
  final VoidCallback? onEdit;
  const _ItemTile({
    required this.item,
    required this.onToggle,
    required this.onToggleReceived,
    required this.onEdit,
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
    final price = item.done && item.paid != null
        ? '實付 ${_yen(item.paid!)}'
        : item.budget != null
        ? '預算 ${_yen(item.budget!)}'
        : null;
    final sub = [
      if (item.quantity != 1) '×${item.quantity}',
      ?price,
      if (item.client != null) item.client!,
      if (item.placeName != null) item.placeName!,
      if (item.date != null) shoppingDateLabel(item.date!),
      ?item.remark,
    ].join('　');
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        key: Key('shopping-item-${item.index}'),
        leading: item.hasCheckbox
            ? Checkbox(
                key: Key('shopping-check-${item.index}'),
                value: item.done,
                onChanged: onToggle == null ? null : (v) => onToggle!(v!),
              )
            : const Icon(Icons.shopping_basket_outlined),
        title: Text(item.name, style: style),
        subtitle: sub.isEmpty ? null : Text(sub),
        onTap: onEdit,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item.done && item.client != null)
              IconButton(
                key: Key('shopping-received-${item.index}'),
                tooltip: item.received ? '已收款（點一下改回未收）' : '未收款（點一下標記已收）',
                icon: Icon(
                  item.received ? Icons.paid : Icons.currency_exchange_outlined,
                ),
                onPressed: onToggleReceived == null
                    ? null
                    : () => onToggleReceived!(!item.received),
              ),
            if (item.urls.isNotEmpty)
              IconButton(
                key: Key('shopping-link-${item.index}'),
                tooltip: item.urls.first,
                icon: const Icon(Icons.link),
                onPressed: () => _open(item.urls.first),
              ),
          ],
        ),
      ),
    );
  }
}

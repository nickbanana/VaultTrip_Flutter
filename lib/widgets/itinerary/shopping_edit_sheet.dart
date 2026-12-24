import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';

/// 代購編輯面板的結果：存檔（草稿與是否已買）或刪除
class ShoppingEditResult {
  final bool delete;
  final ShoppingDraft draft;
  final bool done;

  /// 把委託人的名字存進 `委託人.md` 名單
  final bool saveClient;

  const ShoppingEditResult.save(
    this.draft, {
    required this.done,
    this.saveClient = false,
  }) : delete = false;

  const ShoppingEditResult.delete()
    : delete = true,
      draft = const ShoppingDraft(name: ''),
      done = false,
      saveClient = false;
}

/// 開代購編輯面板。[item] 為 null 是新增；[clients] 是委託人的選項，
/// [roster] 是 `委託人.md` 名單（輸入名單以外的名字時，可以選擇存進名單）。
/// 取消回傳 null。
Future<ShoppingEditResult?> showShoppingEditSheet(
  BuildContext context, {
  ShoppingItem? item,
  List<String> clients = const [],
  List<String> roster = const [],
}) => showModalBottomSheet<ShoppingEditResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) =>
      _ShoppingEditSheet(item: item, clients: clients, roster: roster),
);

String _ymd(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

class _ShoppingEditSheet extends ConsumerStatefulWidget {
  final ShoppingItem? item;
  final List<String> clients;
  final List<String> roster;
  const _ShoppingEditSheet({
    required this.item,
    required this.clients,
    required this.roster,
  });

  @override
  ConsumerState<_ShoppingEditSheet> createState() => _ShoppingEditSheetState();
}

class _ShoppingEditSheetState extends ConsumerState<_ShoppingEditSheet> {
  late final TextEditingController _name;
  late final TextEditingController _client;
  late final TextEditingController _budget;
  late final TextEditingController _paid;
  late final TextEditingController _place;
  late List<String> _placeLinks;
  late final TextEditingController _urls;
  late final TextEditingController _remark;
  late int _quantity;
  late bool _done;
  late bool _received;
  DateTime? _date;
  bool _saveClient = false;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    String amount(double? v) => v == null ? '' : formatAmount(v);
    _name = TextEditingController(text: i?.name ?? '');
    _client = TextEditingController(text: i?.client ?? '');
    _budget = TextEditingController(text: amount(i?.budget));
    _paid = TextEditingController(text: amount(i?.paid));
    _placeLinks = [...?i?.placeLinks];
    _place = TextEditingController(text: placePlainTextOf(i?.place));
    _urls = TextEditingController(text: (i?.urls ?? const []).join('\n'));
    _remark = TextEditingController(text: i?.remark ?? '');
    _quantity = i?.quantity ?? 1;
    _done = i?.done ?? false;
    _received = i?.received ?? false;
    _date = i?.date;
    _name.addListener(() => setState(() {}));
    _client.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_name, _client, _budget, _paid, _place, _urls, _remark]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final urls = [
      for (final line in _urls.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    Navigator.pop(
      context,
      ShoppingEditResult.save(
        ShoppingDraft(
          name: _name.text.trim(),
          client: _client.text.trim(),
          quantity: _quantity,
          budget: parseAmount(_budget.text),
          paid: parseAmount(_paid.text),
          place: composePlace(_placeLinks, _place.text),
          date: _date,
          urls: urls,
          received: _received,
          remark: _remark.text.trim(),
        ),
        done: _done,
        saveClient: _saveClient && _canSaveClient,
      ),
    );
  }

  /// 輸入了名單裡沒有的委託人名字
  bool get _canSaveClient {
    final c = _client.text.trim();
    return c.isNotEmpty && !widget.roster.contains(c);
  }

  /// 從旅途的景點清單挑一個景點，地點寫成 `[[景點清單#景點|景點]]`
  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context);
    if (link != null && mounted) _addLink(link);
  }

  /// 加一個候選景點；已經有的不重複加
  void _addLink(String wikilink) {
    final link = wikilink.startsWith('[[') && wikilink.endsWith(']]')
        ? wikilink.substring(2, wikilink.length - 2)
        : wikilink;
    if (_placeLinks.contains(link)) return;
    setState(() => _placeLinks = [..._placeLinks, link]);
  }

  /// 開新增景點畫面；存好回來，把新景點的連結帶進地點。
  /// 有多份景點清單時先問要加進哪一份。
  Future<void> _addPlace() async {
    final lists = (ref.read(parsedNotesProvider).value?.notes ?? const [])
        .whereType<LocationNote>()
        .toList();
    if (lists.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('旅途裡還沒有景點清單，沒辦法新增景點')));
      return;
    }
    final target = lists.length == 1
        ? lists.first
        : await showDialog<LocationNote>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('加進哪一份景點清單？'),
              children: [
                for (final n in lists)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, n),
                    child: Text(n.title),
                  ),
              ],
            ),
          );
    if (target == null || !mounted) return;
    Future<Set<String>> links() async {
      final schema = ref.read(activeSchemaProvider);
      final index = await ref.read(wikiLinkIndexProvider.future);
      final notes = ref.read(parsedNotesProvider).value?.notes ?? const [];
      if (schema == null) return {};
      return {
        for (final c in collectPlaceCandidates(
          notes: notes,
          schema: schema,
          index: index,
        ))
          c.wikilink,
      };
    }

    final before = await links();
    if (!mounted) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddPlaceScreen(note: target)),
    );
    if (saved != true || !mounted) return;
    await ref.read(parsedNotesProvider.notifier).updateNotes();
    final added = (await links()).difference(before);
    if (added.isNotEmpty && mounted) {
      _addLink(added.first);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _confirmDelete() async {
    final extra = widget.item!.notes.isEmpty ? '' : '，連同底下的說明';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('刪除這筆代購？'),
        content: Text('「${widget.item!.name}」會從筆記刪除$extra。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('刪除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      Navigator.pop(context, const ShoppingEditResult.delete());
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.item != null;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              existing ? '編輯代購' : '新增代購',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('shopping-name'),
              controller: _name,
              decoration: const InputDecoration(labelText: '品名'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-client'),
              controller: _client,
              decoration: const InputDecoration(labelText: '委託人（沒寫就是自己的）'),
            ),
            if (widget.clients.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final c in widget.clients)
                    ActionChip(
                      label: Text(c),
                      onPressed: () => setState(() => _client.text = c),
                    ),
                ],
              ),
            if (_canSaveClient)
              CheckboxListTile(
                key: const Key('shopping-save-client'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text('把「${_client.text.trim()}」存進委託人名單'),
                value: _saveClient,
                onChanged: (v) => setState(() => _saveClient = v ?? false),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('數量'),
                IconButton(
                  key: const Key('shopping-qty-minus'),
                  icon: const Icon(Icons.remove),
                  onPressed: _quantity > 1
                      ? () => setState(() => _quantity--)
                      : null,
                ),
                Text('$_quantity'),
                IconButton(
                  key: const Key('shopping-qty-plus'),
                  icon: const Icon(Icons.add),
                  onPressed: () => setState(() => _quantity++),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('shopping-budget'),
                    controller: _budget,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '預算（單價）',
                      prefixText: '¥',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('shopping-paid'),
                    controller: _paid,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '實付（單價）',
                      prefixText: '¥',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-place'),
              controller: _place,
              decoration: const InputDecoration(labelText: '地點（可加多個候選景點）'),
            ),
            if (_placeLinks.isNotEmpty)
              Wrap(
                spacing: 8,
                children: [
                  for (final l in _placeLinks)
                    InputChip(
                      key: Key('shopping-place-chip-${placeLinkLabel(l)}'),
                      avatar: const Icon(Icons.place_outlined, size: 18),
                      label: Text(placeLinkLabel(l)),
                      onDeleted: () => setState(
                        () => _placeLinks = [
                          for (final x in _placeLinks)
                            if (x != l) x,
                        ],
                      ),
                    ),
                ],
              ),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  key: const Key('shopping-pick-place'),
                  avatar: const Icon(Icons.place_outlined, size: 18),
                  label: const Text('選景點'),
                  onPressed: _pickPlace,
                ),
                ActionChip(
                  key: const Key('shopping-add-place'),
                  avatar: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: const Text('新增景點'),
                  onPressed: _addPlace,
                ),
              ],
            ),
            ListTile(
              key: const Key('shopping-date'),
              contentPadding: EdgeInsets.zero,
              title: const Text('預計購買日'),
              subtitle: Text(_date == null ? '還沒定哪天' : _ymd(_date!)),
              onTap: _pickDate,
              trailing: _date == null
                  ? const Icon(Icons.event_outlined)
                  : IconButton(
                      key: const Key('shopping-date-clear'),
                      tooltip: '清除日期',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _date = null),
                    ),
            ),
            TextField(
              key: const Key('shopping-urls'),
              controller: _urls,
              keyboardType: TextInputType.url,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(labelText: '參考網址（一行一個）'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-remark'),
              controller: _remark,
              decoration: const InputDecoration(labelText: '備註'),
            ),
            SwitchListTile(
              key: const Key('shopping-done'),
              contentPadding: EdgeInsets.zero,
              title: const Text('已買'),
              value: _done,
              onChanged: (v) => setState(() => _done = v),
            ),
            SwitchListTile(
              key: const Key('shopping-received'),
              contentPadding: EdgeInsets.zero,
              title: const Text('已收款'),
              value: _received,
              onChanged: (v) => setState(() => _received = v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (existing)
                  TextButton(
                    key: const Key('shopping-delete'),
                    onPressed: _confirmDelete,
                    child: const Text('刪除'),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                FilledButton(
                  key: const Key('shopping-save'),
                  onPressed: _name.text.trim().isEmpty ? null : _save,
                  child: const Text('儲存'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

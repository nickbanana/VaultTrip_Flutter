import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/widgets/common/app_image.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/image_picking_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 代購編輯面板的結果：存檔（草稿與是否已買）或刪除
class ShoppingEditResult {
  final bool delete;
  final ShoppingDraft draft;
  final bool done;

  /// 把委託人的名字存進 `委託人.md` 名單
  final bool saveClient;

  /// 新加、還沒存檔的圖片；[draft] 的 `images` 只有留下來的舊圖
  final List<Uint8List> newImages;

  const ShoppingEditResult.save(
    this.draft, {
    required this.done,
    this.saveClient = false,
    this.newImages = const [],
  }) : delete = false;

  const ShoppingEditResult.delete()
    : delete = true,
      draft = const ShoppingDraft(name: ''),
      done = false,
      saveClient = false,
      newImages = const [];
}

/// 開代購編輯面板。[item] 為 null 是新增；[clients] 是委託人的選項，
/// [roster] 是 `委託人.md` 名單（輸入名單以外的名字時，可以選擇存進名單）。
/// [sourcePath] 是項目所在的筆記，找圖片用。取消回傳 null。
Future<ShoppingEditResult?> showShoppingEditSheet(
  BuildContext context, {
  ShoppingItem? item,
  List<String> clients = const [],
  List<String> roster = const [],
  String? sourcePath,
}) => showModalBottomSheet<ShoppingEditResult>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _ShoppingEditSheet(
    item: item,
    clients: clients,
    roster: roster,
    sourcePath: sourcePath,
  ),
);

class _ShoppingEditSheet extends ConsumerStatefulWidget {
  final ShoppingItem? item;
  final List<String> clients;
  final List<String> roster;
  final String? sourcePath;
  const _ShoppingEditSheet({
    required this.item,
    required this.clients,
    required this.roster,
    required this.sourcePath,
  });

  @override
  ConsumerState<_ShoppingEditSheet> createState() => _ShoppingEditSheetState();
}

class _ShoppingEditSheetState extends ConsumerState<_ShoppingEditSheet> {
  late final TextEditingController _name;
  late final TextEditingController _client;
  late final TextEditingController _budget;
  late final TextEditingController _paid;
  late final TextEditingController _paidSum;
  late final TextEditingController _place;
  late List<String> _placeLinks;
  late final TextEditingController _urls;
  late final TextEditingController _remark;
  late int _quantity;
  late bool _done;
  late bool _received;
  DateTime? _date;
  bool _saveClient = false;

  /// 留下來的舊圖（連結路徑）與新加、已處理好的圖
  late List<String> _images = [...?widget.item?.images];
  final List<Uint8List> _newImages = [];
  bool _addingImages = false;
  String? _imageError;

  String get _unit =>
      (ref.read(activeSchemaProvider)?.dayItem.expenses ??
              ExpenseSchema.defaults)
          .unit;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    String amount(double? v) => v == null ? '' : formatAmount(v);
    _name = TextEditingController(text: i?.name ?? '');
    _client = TextEditingController(text: i?.client ?? '');
    _budget = TextEditingController(text: amount(i?.budget));
    _paid = TextEditingController(text: amount(i?.paid));
    _paidSum = TextEditingController(text: amount(i?.paidSum));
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
    for (final c in [
      _name,
      _client,
      _budget,
      _paid,
      _paidSum,
      _place,
      _urls,
      _remark,
    ]) {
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
          paidSum: parseAmount(_paidSum.text),
          place: composePlace(_placeLinks, _place.text),
          date: _date,
          urls: urls,
          images: _images,
          received: _received,
          remark: _remark.text.trim(),
        ),
        done: _done,
        saveClient: _saveClient && _canSaveClient,
        newImages: _newImages,
      ),
    );
  }

  /// 選圖或拍照，處理好先放著，按儲存才寫檔。
  /// 一張一張處理：手機原圖很大，不要同時全部放進記憶體。
  Future<void> _addImages({required bool camera}) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _addingImages = true;
      _imageError = null;
    });
    String? error;
    try {
      final process = ref.read(imageProcessingProvider);
      final List<XFile> files = await ref.read(imagePickingProvider)(
        camera: camera,
      );
      var failed = 0;
      for (final file in files) {
        if (!mounted) return;
        try {
          final image = await process(await file.readAsBytes());
          if (!mounted) return;
          setState(() => _newImages.add(image));
        } catch (e) {
          recordError(e, what: l10n.shopImageFailed(1));
          failed++;
        }
      }
      if (failed > 0) error = l10n.shopImageFailed(failed);
    } catch (e) {
      recordError(e, what: l10n.shopImagePickFailed);
      error = l10n.shopImagePickFailed;
    }
    if (!mounted) return;
    setState(() {
      _addingImages = false;
      _imageError = error;
    });
  }

  /// 舊圖在前、新圖在後的第 [index] 張
  void _removeImage(int index) => setState(() {
    if (index < _images.length) {
      _images = [..._images]..removeAt(index);
    } else {
      _newImages.removeAt(index - _images.length);
    }
  });

  Widget _imageSection(AppLocalizations l10n) {
    final images = <AppImage>[
      for (final link in _images)
        VaultAppImage(link, sourcePath: widget.sourcePath),
      for (final bytes in _newImages) MemoryAppImage(bytes),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 和上面「預計購買日」的標題同樣大小
        Text(l10n.shopImages, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 8),
        if (images.isNotEmpty) ...[
          Wrap(
            runSpacing: 8,
            children: [
              for (var i = 0; i < images.length; i++)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ImageThumbnail(
                      key: Key('shopping-image-$i'),
                      images: images,
                      initial: i,
                      title: _name.text.trim(),
                      size: 72,
                      showCount: false,
                    ),
                    IconButton(
                      key: Key('shopping-image-remove-$i'),
                      tooltip: l10n.shopImageRemove,
                      icon: const Icon(Icons.close),
                      onPressed: () => _removeImage(i),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ActionChip(
              key: const Key('shopping-images-gallery'),
              avatar: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text(l10n.shopImageGallery),
              onPressed: _addingImages ? null : () => _addImages(camera: false),
            ),
            ActionChip(
              key: const Key('shopping-images-camera'),
              avatar: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Text(l10n.shopImageCamera),
              onPressed: _addingImages ? null : () => _addImages(camera: true),
            ),
            if (_addingImages)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        if (_imageError case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  /// 輸入了名單裡沒有的委託人名字
  bool get _canSaveClient {
    final c = _client.text.trim();
    return c.isNotEmpty && !widget.roster.contains(c);
  }

  /// 從旅途的景點清單挑一個景點，地點寫成 `[[景點清單#景點|景點]]`；
  /// 只知道在哪一帶買時選整份清單，寫成 `[[景點清單]]`
  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context, wholeLists: true);
    if (link != null && mounted) _addLink(link);
  }

  /// 加一個候選景點；已經有的不重複加
  void _addLink(String wikilink) {
    final link = wikilink.substring(2, wikilink.length - 2);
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).shopEditNoPlaceList),
        ),
      );
      return;
    }
    final target = lists.length == 1
        ? lists.first
        : await showDialog<LocationNote>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: Text(AppLocalizations.of(context).shopEditWhichPlaceList),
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
    final extra = widget.item!.notes.isEmpty
        ? ''
        : AppLocalizations.of(context).shopEditWithNotes;
    final ok = await confirmDialog(
      context,
      title: AppLocalizations.of(context).shopEditDeleteTitle,
      message: AppLocalizations.of(
        context,
      ).shopDeleteMessage(widget.item!.name, extra),
      confirmLabel: AppLocalizations.of(context).commonDelete,
    );
    if (ok && mounted) {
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
              existing
                  ? AppLocalizations.of(context).shopEditTitle
                  : AppLocalizations.of(context).shopAddTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('shopping-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shopItemName,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-client'),
              controller: _client,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shopClientHint,
              ),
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
                title: Text(
                  AppLocalizations.of(
                    context,
                  ).shopEditSaveClient(_client.text.trim()),
                ),
                value: _saveClient,
                onChanged: (v) => setState(() => _saveClient = v ?? false),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(AppLocalizations.of(context).shopQuantity),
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
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).shopBudget,
                      suffixText: _unit,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('shopping-paid'),
                    controller: _paid,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).shopActual,
                      suffixText: _unit,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-paid-sum'),
              controller: _paidSum,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shopPaidSum,
                helperText: AppLocalizations.of(context).shopPaidSumHelp,
                suffixText: _unit,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-place'),
              controller: _place,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shopPlaceMulti,
              ),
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
                  label: Text(AppLocalizations.of(context).shopPickPlace),
                  onPressed: _pickPlace,
                ),
                ActionChip(
                  key: const Key('shopping-add-place'),
                  avatar: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: Text(AppLocalizations.of(context).placeAdd),
                  onPressed: _addPlace,
                ),
              ],
            ),
            ListTile(
              key: const Key('shopping-date'),
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context).shopPlannedDate),
              subtitle: Text(
                _date == null
                    ? AppLocalizations.of(context).shopDateUndecided
                    : formatDate(_date!),
              ),
              onTap: _pickDate,
              trailing: _date == null
                  ? const Icon(Icons.event_outlined)
                  : IconButton(
                      key: const Key('shopping-date-clear'),
                      tooltip: AppLocalizations.of(context).shopClearDate,
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _date = null),
                    ),
            ),
            TextField(
              key: const Key('shopping-urls'),
              controller: _urls,
              // 不用 TextInputType.url：那種鍵盤的右下角是「完成」，打不出第二行
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              minLines: 1,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shopUrls,
              ),
            ),
            const SizedBox(height: 8),
            _imageSection(AppLocalizations.of(context)),
            const SizedBox(height: 8),
            TextField(
              key: const Key('shopping-remark'),
              controller: _remark,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).shopNote,
              ),
            ),
            SwitchListTile(
              key: const Key('shopping-done'),
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context).shoppingBought),
              value: _done,
              onChanged: (v) => setState(() => _done = v),
            ),
            SwitchListTile(
              key: const Key('shopping-received'),
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context).settleReceived),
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
                    child: Text(AppLocalizations.of(context).commonDelete),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(AppLocalizations.of(context).commonCancel),
                ),
                FilledButton(
                  key: const Key('shopping-save'),
                  onPressed: _name.text.trim().isEmpty || _addingImages
                      ? null
                      : _save,
                  child: Text(AppLocalizations.of(context).commonSave),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

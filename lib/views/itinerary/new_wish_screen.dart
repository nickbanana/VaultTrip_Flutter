import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart'
    show defaultWishlistFolder;
import 'package:vault_trip/services/onboarding/new_trip.dart' show nameProblem;
import 'package:vault_trip/services/schema/shopping_list.dart'
    show placeLinkLabel;
import 'package:vault_trip/services/storage/new_note.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';

/// 新增一個待選行程（一個檔案）。存好回傳路徑，取消是 null。
Future<String?> openNewWishScreen(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push<String>(MaterialPageRoute(builder: (_) => const NewWishScreen()));

class NewWishScreen extends ConsumerStatefulWidget {
  const NewWishScreen({super.key});

  @override
  ConsumerState<NewWishScreen> createState() => _NewWishScreenState();
}

class _NewWishScreenState extends ConsumerState<NewWishScreen> {
  final _name = TextEditingController();
  final _region = TextEditingController();
  final _description = TextEditingController();
  final _point = TextEditingController();

  /// 要去的點：景點連結（`[[…]]`）或自己打的文字
  final _points = <String>[];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _region, _description, _point]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      _points.isNotEmpty ||
      [
        _name,
        _region,
        _description,
        _point,
      ].any((c) => c.text.trim().isNotEmpty);

  void _add(String point) {
    final text = point.trim();
    if (text.isEmpty || _points.contains(text)) return;
    setState(() => _points.add(text));
  }

  void _addTyped() {
    _add(_point.text);
    _point.clear();
  }

  Future<void> _save() async {
    final schema = ref.read(activeSchemaProvider);
    if (schema == null) return;
    // 打了還沒按加入的也算
    _addTyped();
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final path = await createWish(
        storage: await ref.read(vaultStorageProvider.future),
        schema: schema,
        folder:
            ref.read(effectiveWishlistFolderProvider) ?? defaultWishlistFolder,
        name: _name.text,
        content: newWishContent(
          region: _region.text,
          description: _description.text,
          points: _points,
        ),
      );
      await ref.read(parsedNotesProvider.notifier).updateNotes();
      navigator.pop(path);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '沒有存成：$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    final problem = nameProblem(name);
    final folder =
        ref.watch(effectiveWishlistFolderProvider) ?? defaultWishlistFolder;
    return PopScope(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        final navigator = Navigator.of(context);
        if (await confirmDiscardDialog(context)) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('新增待選行程'),
          actions: [
            TextButton(
              key: const Key('new-wish-save'),
              onPressed: name.isEmpty || problem != null || _saving
                  ? null
                  : _save,
              child: Text(_saving ? '儲存中…' : '儲存'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              key: const Key('new-wish-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: '名稱',
                hintText: '川越一日',
                helperText: '存成 $folder/${name.isEmpty ? '名稱' : name}.md',
                errorText: problem,
                errorMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('new-wish-region'),
              controller: _region,
              decoration: const InputDecoration(
                labelText: '區域（可不填）',
                helperText: '有選景點時，會依景點所在的清單分區',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('new-wish-description'),
              controller: _description,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: '說明（可不填）'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Text('要去的點', style: Theme.of(context).textTheme.labelLarge),
            for (final (i, point) in _points.indexed)
              ListTile(
                key: Key('new-wish-point-$i'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  point.startsWith('[[')
                      ? Icons.place_outlined
                      : Icons.circle_outlined,
                ),
                title: Text(
                  point.startsWith('[[')
                      ? placeLinkLabel(point.substring(2, point.length - 2))
                      : point,
                ),
                trailing: IconButton(
                  tooltip: '移除',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _points.removeAt(i)),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('new-wish-point'),
                    controller: _point,
                    decoration: const InputDecoration(labelText: '還沒建景點的直接打字'),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _addTyped(),
                  ),
                ),
                IconButton(
                  key: const Key('new-wish-point-add'),
                  tooltip: '加入',
                  icon: const Icon(Icons.add),
                  onPressed: _point.text.trim().isEmpty ? null : _addTyped,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('new-wish-pick-place'),
                icon: const Icon(Icons.place_outlined),
                label: const Text('從景點清單選'),
                onPressed: () async {
                  final link = await showPlacePicker(context);
                  if (link != null && mounted) _add(link);
                },
              ),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error,
                  key: const Key('new-wish-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

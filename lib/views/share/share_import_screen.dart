import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/place_proximity.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/share_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/share/maps_share.dart';
import 'package:vault_trip/services/share/short_link_resolver.dart';
import 'package:vault_trip/services/share/tabelog_page.dart';
import 'package:vault_trip/services/share/tabelog_share.dart';
import 'package:vault_trip/services/storage/place_list_creator.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';

/// 從 Google 地圖分享進來：解析網址、選清單，再進新增景點表單
class ShareImportScreen extends ConsumerStatefulWidget {
  final String sharedText;
  const ShareImportScreen({super.key, required this.sharedText});

  @override
  ConsumerState<ShareImportScreen> createState() => _ShareImportScreenState();
}

class _ShareImportScreenState extends ConsumerState<ShareImportScreen> {
  /// Tabelog 的名稱與網址直接可用；座標要下載店家頁面才有
  late final TabelogShare? _tabelog = parseTabelogShare(widget.sharedText);

  late final Uri? _url = findMapsUrl(widget.sharedText) ?? _tabelog?.url;

  /// 解析中為 false
  bool _resolved = false;

  /// 展開或解析失敗時為 null
  SharedPlace? _place;

  bool _creating = false;

  @override
  void initState() {
    super.initState();
    final tabelog = _tabelog;
    if (tabelog != null) {
      _resolveTabelog(tabelog);
    } else if (_url != null) {
      _resolve(_url);
    }
  }

  Future<void> _resolveTabelog(TabelogShare share) async {
    final coordinates = await fetchTabelogCoordinates(
      share.url,
      fetch: ref.read(tabelogPageFetcherProvider),
    );
    if (!mounted) return;
    setState(() {
      _resolved = true;
      _place = (
        name: share.name,
        latitude: coordinates?.latitude,
        longitude: coordinates?.longitude,
      );
    });
  }

  Future<void> _resolve(Uri url) async {
    final longUrl = await resolveMapsUrl(
      url,
      fetch: ref.read(redirectFetcherProvider),
    );
    // 使用者可能已經按返回
    if (!mounted) return;
    setState(() {
      _resolved = true;
      _place = longUrl == null ? null : parseSharedPlace(longUrl);
    });
  }

  GeoPoint? get _point {
    final latitude = _place?.latitude;
    final longitude = _place?.longitude;
    if (latitude == null || longitude == null) return null;
    return (
      latitude: double.parse(latitude),
      longitude: double.parse(longitude),
    );
  }

  void _openForm(LocationNote note) {
    final latitude = _place?.latitude;
    final longitude = _place?.longitude;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => AddPlaceScreen(
          note: note,
          initialName: _place?.name,
          initialUrl: _url.toString(),
          initialCoordinates: latitude == null || longitude == null
              ? null
              : (latitude: latitude, longitude: longitude),
          notice: _point == null ? '取不到座標，請手動補上' : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('加入景點')),
    body: _body(),
  );

  Widget _message(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  Widget _loading(String text) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        Text(text),
      ],
    ),
  );

  Widget _body() {
    if (_url == null) return _message('只支援 Google 地圖與 Tabelog 的分享');
    final settings = ref.watch(settingsProvider).value;
    if (settings != null && (settings.vaultPath ?? '').isEmpty) {
      return _message('請先選擇旅途資料夾');
    }
    final notes = ref.watch(parsedNotesProvider);
    final schema = ref.watch(activeSchemaProvider);
    if (notes.hasError) return _message('無法讀取筆記：${notes.error}');
    final state = notes.value;
    if (!_resolved || settings == null || state == null || schema == null) {
      return _loading('解析中…');
    }
    return _list(state.notes.whereType<LocationNote>(), schema);
  }

  Widget _list(Iterable<LocationNote> all, VaultSchema schema) {
    final point = _point;
    final entries = [
      for (final note in all)
        if (placeSectionsOf(note, schema).isNotEmpty)
          (
            note: note,
            distance: point == null
                ? null
                : nearestDistance(note, schema.placeItem, point),
          ),
    ];
    // 近的在前；沒有距離的排最後，依檔名
    entries.sort((a, b) {
      final byDistance = (a.distance ?? double.infinity).compareTo(
        b.distance ?? double.infinity,
      );
      return byDistance != 0
          ? byDistance
          : p.basename(a.note.filePath).compareTo(p.basename(b.note.filePath));
    });

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            entries.isEmpty
                ? '還沒有景點清單，先建立一份'
                : '要把「${_place?.name ?? '這個地點'}」加到哪一份清單？',
          ),
        ),
        for (final (index, entry) in entries.indexed)
          Card(
            child: ListTile(
              title: Text(entry.note.title),
              subtitle: entry.distance == null
                  ? null
                  : Text(
                      '${index == 0 ? '最近 · ' : ''}'
                      '${_formatDistance(entry.distance!)}',
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openForm(entry.note),
            ),
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.add),
            title: const Text('建立新清單'),
            enabled: !_creating,
            onTap: () => _createList(schema),
          ),
        ),
      ],
    );
  }

  /// 回傳 (名稱, 資料夾)；取消時為 null
  Future<NewListAnswer?> _askNewList(
    List<String> directories,
    String initialDirectory,
  ) => showDialog<NewListAnswer>(
    context: context,
    builder: (_) => _NewListDialog(
      directories: directories,
      initialDirectory: initialDirectory,
    ),
  );

  Future<void> _createList(VaultSchema schema) async {
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final defaultExists = await storage.isDirectory(placeListDirectory);
      if (!mounted) return;
      final suggested = directoryForNewPlaceList(
        ref
                .read(parsedNotesProvider)
                .value
                ?.notes
                .whereType<LocationNote>()
                .map((note) => note.filePath) ??
            const [],
        defaultDirectoryExists: defaultExists,
      );
      final directories = await candidateDirectories(
        storage,
        extra: [suggested],
      );
      if (!mounted) return;
      final answer = await _askNewList(directories, suggested);
      if (answer == null || !mounted) return;
      setState(() => _creating = true);
      final path = await createPlaceList(
        storage: storage,
        schema: schema,
        name: answer.name,
        directory: answer.directory,
      );
      await ref.read(parsedNotesProvider.notifier).updateNotes();
      if (!mounted) return;
      final note = ref
          .read(parsedNotesProvider)
          .value
          ?.notes
          .whereType<LocationNote>()
          .where((note) => note.filePath == path)
          .firstOrNull;
      if (note == null) throw const PlaceInsertException('找不到剛建立的清單');
      _openForm(note);
    } on PlaceInsertException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      _showMessage('無法建立清單：$e');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

String _formatDistance(double meters) => meters < 1000
    ? '${meters.round()} 公尺'
    : '${(meters / 1000).toStringAsFixed(1)} 公里';

typedef NewListAnswer = ({String name, String directory});

/// 建立新清單：名稱與資料夾。輸入框的 controller 由 State 持有，
/// 對話框關閉動畫結束後才會 dispose。
class _NewListDialog extends StatefulWidget {
  final List<String> directories;
  final String initialDirectory;
  const _NewListDialog({
    required this.directories,
    required this.initialDirectory,
  });

  @override
  State<_NewListDialog> createState() => _NewListDialogState();
}

class _NewListDialogState extends State<_NewListDialog> {
  final _controller = TextEditingController();
  late String _directory = widget.initialDirectory;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('建立新清單'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '清單名稱'),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _directory,
          isExpanded: true,
          decoration: const InputDecoration(labelText: '放在哪個資料夾'),
          items: [
            for (final dir in widget.directories)
              DropdownMenuItem(
                value: dir,
                child: Text(dir.isEmpty ? '（根目錄）' : dir),
              ),
          ],
          onChanged: (value) =>
              setState(() => _directory = value ?? _directory),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, (
          name: _controller.text,
          directory: _directory,
        )),
        child: const Text('建立'),
      ),
    ],
  );
}

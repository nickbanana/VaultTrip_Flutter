import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/widgets/common/messages.dart';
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
import 'package:vault_trip/services/storage/new_note.dart';
import 'package:vault_trip/services/storage/place_list_creator.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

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
          notice: _point == null
              ? AppLocalizations.of(context).shareNoCoordinates
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).shareAddPlace)),
    body: _body(),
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
    if (_url == null) {
      return CenteredMessage(AppLocalizations.of(context).shareUnsupported);
    }
    final settings = ref.watch(settingsProvider).value;
    if (settings != null && (settings.vaultPath ?? '').isEmpty) {
      return CenteredMessage(
        AppLocalizations.of(context).shareChooseFolderFirst,
      );
    }
    final notes = ref.watch(parsedNotesProvider);
    final schema = ref.watch(activeSchemaProvider);
    if (notes.hasError) {
      return CenteredMessage(
        AppLocalizations.of(context).shareReadFailed(notes.error!),
      );
    }
    final state = notes.value;
    if (!_resolved || settings == null || state == null || schema == null) {
      return _loading(AppLocalizations.of(context).shareParsing);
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
                ? AppLocalizations.of(context).shareNoPlaceList
                : AppLocalizations.of(context).shareWhichList(
                    _place?.name ?? AppLocalizations.of(context).shareThisPlace,
                  ),
          ),
        ),
        for (final (index, entry) in entries.indexed)
          Card(
            child: ListTile(
              title: Text(entry.note.title),
              subtitle: entry.distance == null
                  ? null
                  : Text(
                      index == 0
                          ? AppLocalizations.of(context).shareNearest(
                              _formatDistance(context, entry.distance!),
                            )
                          : _formatDistance(context, entry.distance!),
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openForm(entry.note),
            ),
          ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.add),
            title: Text(AppLocalizations.of(context).shareCreateList),
            enabled: !_creating,
            onTap: () => _createList(schema),
          ),
        ),
      ],
    );
  }

  Future<void> _createList(VaultSchema schema) async {
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final defaultExists = await storage.isDirectory(placeListDirectory);
      if (!mounted) return;
      final suggested = folderForPlaceList(
        schema,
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
      final answer = await showDialog<NewListAnswer>(
        context: context,
        builder: (_) => _NewListDialog(
          directories: directories,
          initialDirectory: suggested,
        ),
      );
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
      if (note == null) {
        throw PlaceInsertException(
          AppLocalizations.of(context).shareListNotFound,
        );
      }
      _openForm(note);
    } on PlaceInsertException catch (e) {
      recordError(e);
      _showMessage(e.message);
    } catch (e) {
      recordError(e);
      _showMessage(AppLocalizations.of(context).shareCreateListFailed(e));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showMessage(message);
  }
}

String _formatDistance(BuildContext context, double meters) {
  final l10n = AppLocalizations.of(context);
  return meters < 1000
      ? l10n.distanceMeters(meters.round())
      : l10n.distanceKm((meters / 1000).toStringAsFixed(1));
}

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
    title: Text(AppLocalizations.of(context).shareCreateList),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).shareListName,
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _directory,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context).shareWhichFolder,
          ),
          items: [
            for (final dir in widget.directories)
              DropdownMenuItem(
                value: dir,
                child: Text(
                  dir.isEmpty
                      ? AppLocalizations.of(context).shareRootFolder
                      : dir,
                ),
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
        child: Text(AppLocalizations.of(context).commonCancel),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, (
          name: _controller.text,
          directory: _directory,
        )),
        child: Text(AppLocalizations.of(context).commonCreate),
      ),
    ],
  );
}

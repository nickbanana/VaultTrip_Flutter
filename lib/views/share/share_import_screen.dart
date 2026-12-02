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
import 'package:vault_trip/services/share/maps_share.dart';
import 'package:vault_trip/services/share/short_link_resolver.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';

/// 從 Google 地圖分享進來：解析網址、選清單，再進新增景點表單
class ShareImportScreen extends ConsumerStatefulWidget {
  final String sharedText;
  const ShareImportScreen({super.key, required this.sharedText});

  @override
  ConsumerState<ShareImportScreen> createState() => _ShareImportScreenState();
}

class _ShareImportScreenState extends ConsumerState<ShareImportScreen> {
  late final Uri? _url = findMapsUrl(widget.sharedText);

  /// 解析中為 false
  bool _resolved = false;

  /// 展開或解析失敗時為 null
  SharedPlace? _place;

  @override
  void initState() {
    super.initState();
    if (_url != null) _resolve(_url);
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
    if (_url == null) return _message('只支援 Google 地圖的分享');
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
    if (entries.isEmpty) return _message('沒有可加入景點的清單');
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
          child: Text('要把「${_place?.name ?? '這個地點'}」加到哪一份清單？'),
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
      ],
    );
  }
}

String _formatDistance(double meters) => meters < 1000
    ? '${meters.round()} 公尺'
    : '${(meters / 1000).toStringAsFixed(1)} 公里';

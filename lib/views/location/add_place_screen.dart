import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/place_proximity.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/place_input.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/location/map_picker_screen.dart';

/// [note] 裡可以放景點的區塊標題（依檔案順序）
List<String> placeSectionsOf(LocationNote note, VaultSchema schema) {
  final headings = {
    for (final section in schema.placeList.sections)
      if (section.hasItems) section.heading,
  };
  return note.data.keys.where(headings.contains).toList();
}

/// 把景點加進既有的景點清單；欄位依 schema 產生
class AddPlaceScreen extends ConsumerStatefulWidget {
  final LocationNote note;

  /// 預填內容（分享匯入用）
  final String? initialName;
  final String? initialUrl;
  final ({String latitude, String longitude})? initialCoordinates;

  /// 顯示在表單上方的提示
  final String? notice;

  const AddPlaceScreen({
    super.key,
    required this.note,
    this.initialName,
    this.initialUrl,
    this.initialCoordinates,
    this.notice,
  });

  @override
  ConsumerState<AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends ConsumerState<AddPlaceScreen> {
  /// 以欄位的第一個 key 為索引（座標兩個 key 共用一個輸入框）
  final _controllers = <String, TextEditingController>{};
  final _checked = <String>{};
  String? _section;
  bool _saving = false;
  bool _prefilled = false;

  /// 預填值依 schema 的角色放進對應欄位；只做一次
  void _prefill(ItemSchema item) {
    if (_prefilled) return;
    _prefilled = true;
    void fill(ItemRole role, String? value) {
      final key = item.roles[role]?.first;
      if (key != null && value != null) _controller(key).text = value;
    }

    final point = widget.initialCoordinates;
    fill(ItemRole.name, widget.initialName);
    fill(ItemRole.mapsUrl, widget.initialUrl);
    fill(
      ItemRole.coordinates,
      point == null ? null : '${point.latitude}, ${point.longitude}',
    );
  }

  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, TextEditingController.new);

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _showMessage(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// 表單內容轉成以 schema key 為索引的值；座標認不出時丟例外
  Map<String, String> _values(ItemSchema item) {
    String text(String key) => _controllers[key]?.text.trim() ?? '';
    final values = <String, String>{
      for (final key in item.headerKeys) key: text(key),
    };
    final urlKey = item.roles[ItemRole.mapsUrl]?.first;
    final url = urlKey == null ? '' : text(urlKey);

    for (final field in item.fields) {
      final key = field.keys.first;
      switch (field.type) {
        case FieldType.checkbox:
          values[key] = _checked.contains(key) ? 'x' : '';
        case FieldType.latlng:
          final input = text(key);
          final parsed = parseCoordinateInput(input.isEmpty ? url : input);
          if (parsed == null && input.isNotEmpty) {
            throw const PlaceInsertException('認不出座標');
          }
          values[field.keys[0]] = parsed?.latitude ?? '';
          values[field.keys[1]] = parsed?.longitude ?? '';
        case FieldType.link:
          values[key] = cleanLinkInput(text(key));
        case FieldType.text || FieldType.number:
          values[key] = text(key);
      }
    }

    final idKey = item.roles[ItemRole.placeId]?.first;
    if (idKey != null && (values[idKey] ?? '').isEmpty) {
      values[idKey] = placeIdFromUrl(url) ?? '';
    }
    return values;
  }

  bool _isDuplicate(ItemSchema item, Map<String, String> values) {
    String value(String? key) => values[key] ?? '';
    final keys = item.roles[ItemRole.coordinates];
    final lat = double.tryParse(value(keys?[0]));
    final lng = double.tryParse(value(keys?[1]));
    return isLikelyDuplicate(
      widget.note,
      item,
      name: value(item.roles[ItemRole.name]?.first),
      placeId: value(item.roles[ItemRole.placeId]?.first),
      point: lat == null || lng == null
          ? null
          : (latitude: lat, longitude: lng),
    );
  }

  Future<bool> _confirmDuplicate() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('清單裡已經有這個地點'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('仍要新增'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _save(VaultSchema schema, String section) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final item = schema.placeItem;
      final values = _values(item);
      final error = validatePlaceValues(item, values);
      if (error != null) throw PlaceInsertException(error);

      if (_isDuplicate(item, values) && !await _confirmDuplicate()) {
        return;
      }
      if (!mounted) return;

      final notes = ref.read(parsedNotesProvider.notifier);
      await addPlace(
        storage: await ref.read(vaultStorageProvider.future),
        path: widget.note.filePath,
        schema: schema,
        sectionHeading: section,
        values: values,
      );
      // 已經寫入成功；重新載入失敗不算儲存失敗（清單可以下拉重整）
      try {
        await notes.updateNotes();
      } catch (e) {
        debugPrint('重新載入筆記失敗: $e');
      }
      if (!mounted) return;
      final nameKey = item.roles[ItemRole.name]!.first;
      _showMessage('已新增「${values[nameKey]}」');
      Navigator.of(context).pop();
    } on PlaceInsertException catch (e) {
      if (mounted) _showMessage(e.message);
    } on VaultEditConflict {
      if (mounted) _showMessage('檔案剛被修改，請再按一次儲存');
    } catch (e) {
      if (mounted) _showMessage('無法儲存：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// 地圖起點：清單裡第一個有座標的景點
  LatLng? _firstPlaceCenter(ItemSchema item) {
    for (final value in widget.note.data.values) {
      if (value is! List) continue;
      for (final data in value.cast<Map<String, dynamic>>()) {
        final point = PlaceItemView(item, data).coordinates;
        if (point != null) return LatLng(point.latitude, point.longitude);
      }
    }
    return null;
  }

  Future<void> _pickOnMap(ItemSchema item, String key) async {
    final current = parseCoordinateInput(_controller(key).text);
    final urlKey = item.roles[ItemRole.mapsUrl]?.first;
    final fromUrl = current == null && urlKey != null
        ? parseCoordinateInput(_controller(urlKey).text)
        : null;
    final start = current ?? fromUrl;
    final picked = await Navigator.of(context).push<LatLng>(
      MaterialPageRoute(
        builder: (_) => MapPickerScreen(
          initial: start == null
              ? null
              : LatLng(
                  double.parse(start.latitude),
                  double.parse(start.longitude),
                ),
          fallbackCenter: _firstPlaceCenter(item),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _controller(key).text =
        '${picked.latitude.toStringAsFixed(6)}, '
        '${picked.longitude.toStringAsFixed(6)}';
  }

  Widget _field(ItemSchema item, FieldSchema field) {
    final key = field.keys.first;
    if (field.type == FieldType.checkbox) {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(field.label),
        value: _checked.contains(key),
        onChanged: (value) => setState(
          () => value == true ? _checked.add(key) : _checked.remove(key),
        ),
      );
    }
    final isNote = item.roles[ItemRole.note]?.first == key;
    final label = switch (field.type) {
      FieldType.latlng => '座標或含座標的網址',
      _ when field.unit != null => '${field.label}（${field.unit}）',
      _ => field.label,
    };
    return _input(
      key,
      label,
      keyboardType: field.type == FieldType.number
          ? TextInputType.number
          : isNote
          ? TextInputType.multiline
          : null,
      maxLines: isNote ? null : 1,
      suffixIcon: field.type == FieldType.latlng
          ? IconButton(
              tooltip: '在地圖上選位置',
              icon: const Icon(Icons.add_location_alt_outlined),
              onPressed: () => _pickOnMap(item, key),
            )
          : null,
    );
  }

  Widget _input(
    String key,
    String label, {
    TextInputType? keyboardType,
    int? maxLines = 1,
    Widget? suffixIcon,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: _controller(key),
      keyboardType: keyboardType,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        suffixIcon: suffixIcon,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    final sections = schema == null
        ? const <String>[]
        : placeSectionsOf(widget.note, schema);
    if (schema == null || sections.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('新增景點')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final item = schema.placeItem;
    final section = _section ?? sections.first;
    _prefill(item);

    return Scaffold(
      appBar: AppBar(title: const Text('新增景點')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.notice case final notice?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    notice,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<String>(
                  initialValue: section,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '區塊',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final heading in sections)
                      DropdownMenuItem(value: heading, child: Text(heading)),
                  ],
                  onChanged: (value) => setState(() => _section = value),
                ),
              ),
              for (final key in item.headerKeys)
                _input(
                  key,
                  item.roles[ItemRole.name]?.first == key ? '名稱（必填）' : key,
                ),
              for (final field in item.fields) _field(item, field),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : () => _save(schema, section),
                child: const Text('儲存'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

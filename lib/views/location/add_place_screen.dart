import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/place_proximity.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/place_input.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/schema/place_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/place_rename_files.dart';
import 'package:vault_trip/views/location/map_picker_screen.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// [note] 裡可以放景點的區塊標題（依檔案順序）
List<String> placeSectionsOf(LocationNote note, VaultSchema schema) {
  final headings = {
    for (final section in schema.placeList.sections)
      if (section.hasItems) section.heading,
  };
  return note.data.keys.where(headings.contains).toList();
}

/// 景點無法定位時的說明（內容變了，或畫面上的是兩段合併的結果）
String get placeNotEditableMessage => activeL10n.errPlaceNotEditable;

/// 新增景點，或編輯 [editing] 指的既有景點（儲存成功 pop(true)）；欄位依 schema 產生
class AddPlaceScreen extends ConsumerStatefulWidget {
  final LocationNote note;

  /// 預填內容（分享匯入用）
  final String? initialName;
  final String? initialUrl;
  final ({String latitude, String longitude})? initialCoordinates;

  /// 顯示在表單上方的提示
  final String? notice;

  final PlaceRef? editing;

  const AddPlaceScreen({
    super.key,
    required this.note,
    this.editing,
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

  /// 編輯模式的預填內容，用來判斷哪些欄位改過
  final _initialText = <String, String>{};
  final _initialChecked = <String>{};

  /// 預填值依 schema 的角色放進對應欄位；只做一次
  void _prefill(ItemSchema item) {
    if (_prefilled) return;
    _prefilled = true;
    if (widget.editing case final editing?) {
      _prefillExisting(item, editing);
      return;
    }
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

  void _prefillExisting(ItemSchema item, PlaceRef editing) {
    final values = editablePlaceValues(item, editing.raw);
    void fill(String key, String value) {
      _controller(key).text = value;
      _initialText[key] = value.trim();
    }

    for (final key in item.headerKeys) {
      fill(key, values[key]!);
    }
    for (final field in item.fields) {
      final key = field.keys.first;
      switch (field.type) {
        case FieldType.checkbox:
          if (values[key] == 'x') {
            _checked.add(key);
            _initialChecked.add(key);
          }
        case FieldType.latlng:
          fill(
            key,
            [
              for (final k in field.keys)
                if (values[k]!.isNotEmpty) values[k]!,
            ].join(', '),
          );
        case FieldType.text || FieldType.link || FieldType.number:
          fill(key, values[key]!);
      }
    }
  }

  /// 只包含改過的欄位；座標認不出時丟例外
  Map<String, String> _changes(ItemSchema item) {
    String text(String key) => _controllers[key]?.text.trim() ?? '';
    bool changed(String key) => text(key) != (_initialText[key] ?? '');

    final changes = <String, String>{
      for (final key in item.headerKeys)
        if (changed(key)) key: text(key),
    };
    for (final field in item.fields) {
      final key = field.keys.first;
      switch (field.type) {
        case FieldType.checkbox:
          final checked = _checked.contains(key);
          if (checked != _initialChecked.contains(key)) {
            changes[key] = checked ? 'x' : '';
          }
        case FieldType.latlng:
          if (!changed(key)) continue;
          final parsed = parseCoordinateInput(text(key));
          if (parsed == null && text(key).isNotEmpty) {
            throw PlaceInsertException(
              AppLocalizations.of(context).placeBadCoords,
            );
          }
          changes[field.keys[0]] = parsed?.latitude ?? '';
          changes[field.keys[1]] = parsed?.longitude ?? '';
        case FieldType.link:
          if (changed(key)) changes[key] = cleanLinkInput(text(key));
        case FieldType.text:
          if (changed(key)) {
            changes[key] = multilineValue(_controllers[key]!.text);
          }
        case FieldType.number:
          if (changed(key)) changes[key] = text(key);
      }
    }

    // 網址改過：原本就空著的地圖ID、座標從新網址帶入
    final urlKey = item.roles[ItemRole.mapsUrl]?.first;
    if (urlKey == null || !changes.containsKey(urlKey)) return changes;
    final url = text(urlKey);
    final idKey = item.roles[ItemRole.placeId]?.first;
    if (idKey != null && text(idKey).isEmpty && !changed(idKey)) {
      final id = placeIdFromUrl(url);
      if (id != null) changes[idKey] = id;
    }
    final keys = item.roles[ItemRole.coordinates];
    if (keys != null && text(keys[0]).isEmpty && !changed(keys[0])) {
      final point = parseCoordinateInput(url);
      if (point != null) {
        changes[keys[0]] = point.latitude;
        changes[keys[1]] = point.longitude;
      }
    }
    return changes;
  }

  Future<void> _saveExisting(
    VaultSchema schema,
    PlaceRef editing,
    String section,
  ) async {
    final item = schema.placeItem;
    final changes = _changes(item);
    final notes = ref.read(parsedNotesProvider.notifier);
    final storage = await ref.read(vaultStorageProvider.future);
    final rename = await planPlaceRename(
      storage: storage,
      schema: schema,
      path: widget.note.filePath,
      ref: editing,
      changes: changes,
      targetSection: section,
    );
    var failed = const <String>{};
    if (rename == null) {
      await editPlace(
        storage: storage,
        path: widget.note.filePath,
        schema: schema,
        ref: editing,
        changes: changes,
        targetSection: section,
      );
    } else {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      final confirmed = await confirmDialog(
        context,
        title: l10n.placeRenameTitle(rename.oldName, rename.newName),
        message: l10n.placeRenameAsk(rename.files, rename.links),
        confirmLabel: l10n.placeRenameConfirm,
        confirmKey: const Key('place-rename-confirm'),
        filled: true,
      );
      if (!confirmed) return;
      failed = await applyPlaceRename(
        storage: storage,
        schema: schema,
        plan: rename,
      );
    }
    await notes.updateAfterWrite();
    if (!mounted) return;
    if (failed.isNotEmpty) {
      await _showRenameFailed(failed);
      if (!mounted) return;
    }
    popWithMessage(
      context,
      AppLocalizations.of(
        context,
      ).placeSaved(_controller(item.roles[ItemRole.name]!.first).text.trim()),
      true,
    );
  }

  /// 哪些筆記的連結沒改成；要自己處理，所以用對話框而不是會消失的訊息
  Future<void> _showRenameFailed(Set<String> paths) => showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(AppLocalizations.of(dialog).placeRenameFailedTitle),
      content: SingleChildScrollView(
        child: Text(
          AppLocalizations.of(
            dialog,
          ).placeRenameFailed(paths.map((path) => '・$path').join('\n')),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('place-rename-failed-ok'),
          onPressed: () => Navigator.pop(dialog),
          child: Text(MaterialLocalizations.of(dialog).okButtonLabel),
        ),
      ],
    ),
  );

  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, TextEditingController.new);

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _showMessage(String message) =>
      ScaffoldMessenger.of(context).showMessage(message);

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
            throw PlaceInsertException(
              AppLocalizations.of(context).placeBadCoords,
            );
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

  Future<void> _save(VaultSchema schema, String section) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (widget.editing case final editing?) {
        await _saveExisting(schema, editing, section);
        return;
      }
      final item = schema.placeItem;
      final values = _values(item);
      final error = validatePlaceValues(item, values);
      if (error != null) throw PlaceInsertException(error);

      if (_isDuplicate(item, values) &&
          !await confirmDialog(
            context,
            title: AppLocalizations.of(context).placeDuplicate,
            confirmLabel: AppLocalizations.of(context).placeAddAnyway,
          )) {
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
      await notes.updateAfterWrite();
      if (!mounted) return;
      final nameKey = item.roles[ItemRole.name]!.first;
      popWithMessage(
        context,
        AppLocalizations.of(context).placeAdded(values[nameKey]!),
        true,
      );
    } on PlaceInsertException catch (e) {
      recordError(e);
      if (mounted) _showMessage(e.message);
    } on PlaceNotFoundException catch (e) {
      recordError(e);
      if (mounted) _showMessage(placeNotEditableMessage);
    } on PlaceRenameChangedException catch (e) {
      recordError(e);
      if (mounted) _showMessage(AppLocalizations.of(context).placeSaveAgain);
    } on VaultEditConflict catch (e) {
      recordError(e);
      if (mounted) _showMessage(AppLocalizations.of(context).placeSaveAgain);
    } catch (e) {
      recordError(e);
      if (mounted) _showMessage(AppLocalizations.of(context).cantSave(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickOnMap(ItemSchema item, String key) async {
    final schema = ref.read(activeSchemaProvider);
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
          fallbackCenter: schema == null
              ? null
              : firstPointCenter(listedPlacesOf(widget.note, schema)),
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
      FieldType.latlng => AppLocalizations.of(context).placeCoordsOrUrl,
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
              tooltip: AppLocalizations.of(context).mapPickerTitle,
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
        appBar: AppBar(title: Text(AppLocalizations.of(context).placeAdd)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final item = schema.placeItem;
    final section = _section ?? widget.editing?.section ?? sections.first;
    final title = widget.editing == null
        ? AppLocalizations.of(context).placeAdd
        : AppLocalizations.of(context).placeEdit;
    _prefill(item);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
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
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).placeSection,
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
                  item.roles[ItemRole.name]?.first == key
                      ? AppLocalizations.of(context).placeNameRequired
                      : key,
                ),
              for (final field in item.fields) _field(item, field),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : () => _save(schema, section),
                child: Text(AppLocalizations.of(context).commonSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

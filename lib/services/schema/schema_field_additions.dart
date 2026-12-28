import '../../models/vault_schema.dart';
import 'schema_loader.dart';
import 'schema_text_patcher.dart';
import 'package:vault_trip/l10n/active_l10n.dart';

/// 內建 schema 有、[user] 的景點欄位裡沒有的欄位（新版 App 新增的欄位）。
///
/// 只看單一 key 的欄位；標籤或 key 已被使用者的欄位用掉就不算缺（可能是改過名或改過 key）。
List<FieldSchema> missingPlaceFields(VaultSchema user, VaultSchema builtIn) {
  final labels = {for (final f in user.placeItem.fields) f.label};
  final keys = {
    for (final f in user.placeItem.fields) ...f.keys,
    ...user.placeItem.headerKeys,
  };
  return [
    for (final f in builtIn.placeItem.fields)
      if (f.keys.length == 1 &&
          !labels.contains(f.label) &&
          !keys.contains(f.keys.first))
        f,
  ];
}

const String _manual = '無法自動加入：schema.yml 的寫法不是預期的樣子，請手動加入欄位';

final RegExp _plain = RegExp(r'^[\w\u4e00-\u9fff]+$');
String _scalar(String s) => _plain.hasMatch(s) ? s : _quote(s);

String _quote(String s) {
  if (RegExp(r'[\x00-\x1f]').hasMatch(s)) {
    throw const SchemaPatchException(_manual);
  }
  return '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
}

/// 把 [fields]（內建 schema 的欄位）補進 schema.yml 的景點欄位清單，連同內建 schema 為這些欄位
/// 設定的角色（例如 `closed_days: 公休`，使用者還沒有那個角色才加）。
///
/// 純文字插入，不重新序列化，使用者改過的內容、註解與排版都不動：欄位插在「備註」
/// 欄位之前（備註永遠最後；沒有備註就放最後），角色加在 `roles` 最後。
/// 版面看不懂、或改完載入不了就丟 [SchemaPatchException]，不改任何東西。
String addPlaceFieldsToSchemaText(
  String text,
  List<FieldSchema> fields,
  VaultSchema builtIn,
) {
  if (fields.isEmpty) return text;
  final user = _load(text);
  final (:lines, :nl) = splitYamlLines(text);

  // 先加角色（在欄位清單前面，行號不會受欄位插入影響）
  final newRoles = <(ItemRole, String)>[
    for (final f in fields)
      for (final e in builtIn.placeItem.roles.entries)
        if (e.value.length == 1 &&
            e.value.first == f.keys.first &&
            !user.placeItem.roles.containsKey(e.key))
          (e.key, e.value.first),
  ];

  final rolesBlock = _block(lines, ['items', 'place_item', 'roles']);
  final fieldsBlock = _block(lines, ['items', 'place_item', 'fields']);
  if (fieldsBlock == null || (newRoles.isNotEmpty && rolesBlock == null)) {
    throw const SchemaPatchException(_manual);
  }

  // 欄位項目（`- label:`）的起點
  final entryPattern = RegExp(r'^(\s*)-\s+label:');
  final starts = <int>[
    for (var i = fieldsBlock.from; i < fieldsBlock.to; i++)
      if (entryPattern.hasMatch(lines[i])) i,
  ];
  if (starts.isEmpty) throw const SchemaPatchException(_manual);
  final dash = yamlIndentOf(lines[starts.first]);
  final pad = ' ' * dash;

  // 備註欄位：key 是 note 角色的那一項，插在它前面（連同緊貼的註解）
  final noteKey = user.placeItem.roles[ItemRole.note]?.firstOrNull;
  var insertAt = _contentEnd(lines, fieldsBlock.from, fieldsBlock.to);
  if (noteKey != null) {
    for (var k = 0; k < starts.length; k++) {
      final end = k + 1 < starts.length ? starts[k + 1] : fieldsBlock.to;
      final isNote = [for (var i = starts[k]; i < end; i++) lines[i]].any(
        (l) => RegExp(
          '^\\s*(-\\s+)?key:\\s*"?${RegExp.escape(noteKey)}"?\\s*(#.*)?\$',
        ).hasMatch(l),
      );
      if (isNote) {
        insertAt = starts[k];
        while (insertAt > fieldsBlock.from &&
            lines[insertAt - 1].trim().startsWith('#')) {
          insertAt--;
        }
        break;
      }
    }
  }

  final fieldLines = [
    for (final f in fields) ...[
      '$pad- label: ${_scalar(f.label)}',
      '$pad  key: ${_scalar(f.keys.first)}',
      '$pad  type: ${f.type.name}',
      if (f.unit != null) '$pad  unit: ${_quote(f.unit!)}',
    ],
  ];
  lines.insertAll(insertAt, fieldLines);

  if (newRoles.isNotEmpty) {
    final block = rolesBlock!;
    final at = _contentEnd(lines, block.from, block.to);
    final rolePad =
        ' ' * _childIndent(lines, block.from, block.to, block.indent);
    lines.insertAll(at, [
      for (final (role, key) in newRoles)
        '$rolePad${role.yamlName}: ${_scalar(key)}',
    ]);
  }

  final result = lines.join(nl);
  final after = _load(result);
  final labels = {for (final f in after.placeItem.fields) f.label};
  if (!fields.every((f) => labels.contains(f.label)) ||
      !newRoles.every((r) => after.placeItem.roles.containsKey(r.$1))) {
    throw const SchemaPatchException(_manual);
  }
  return result;
}

VaultSchema _load(String text) {
  try {
    return SchemaLoader().parse(text);
  } on FormatException catch (e) {
    throw SchemaPatchException(activeL10n.errSchemaLoadFailed(e.message));
  }
}

int _contentEnd(List<String> lines, int from, int to) {
  var end = from;
  for (var i = from; i < to; i++) {
    if (!isBlankOrComment(lines[i])) end = i + 1;
  }
  return end;
}

int _childIndent(List<String> lines, int from, int to, int fallbackParent) {
  for (var i = from; i < to; i++) {
    if (!isBlankOrComment(lines[i])) return yamlIndentOf(lines[i]);
  }
  return fallbackParent + 2;
}

/// [path]（一串區塊式 mapping 的 key）指到的那個 key 底下的行範圍 [from, to)；找不到為 null
({int from, int to, int indent})? _block(
  List<String> lines,
  List<String> path,
) {
  var from = 0;
  var to = lines.length;
  var indent = -1;
  for (final key in path) {
    final pattern = RegExp('^(\\s*)${RegExp.escape(key)}:\\s*(#.*)?\$');
    int? childIndent;
    var found = -1;
    for (var i = from; i < to; i++) {
      if (isBlankOrComment(lines[i])) continue;
      childIndent ??= yamlIndentOf(lines[i]);
      if (yamlIndentOf(lines[i]) != childIndent) continue;
      if (pattern.hasMatch(lines[i])) {
        found = i;
        break;
      }
    }
    if (found == -1) return null;
    indent = yamlIndentOf(lines[found]);
    var end = found + 1;
    while (end < lines.length &&
        (isBlankOrComment(lines[end]) || yamlIndentOf(lines[end]) > indent)) {
      end++;
    }
    from = found + 1;
    to = end;
  }
  return (from: from, to: to, indent: indent);
}

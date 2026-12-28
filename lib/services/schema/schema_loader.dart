import 'package:yaml/yaml.dart';

import '../../models/vault_schema.dart';
import 'line_patterns.dart';

/// 讀取並驗證 `schema.yml`。格式有誤時丟出 [FormatException]，
/// 訊息包含出錯的位置（例如 `items.place_item.fields[2].type`）。
class SchemaLoader {
  static const int supportedVersion = 1;

  VaultSchema parse(String source) {
    final Object? root;
    try {
      root = loadYaml(source);
    } on YamlException catch (e) {
      throw FormatException('schema.yml 不是有效的 YAML：${e.message}');
    }
    final rootMap = _map(root, 'schema.yml');

    final version = rootMap['schema_version'];
    if (version is! int) {
      throw const FormatException('schema_version：必須是整數');
    }
    if (version != supportedVersion) {
      throw FormatException(
        'schema_version：不支援版本 $version（目前只支援 $supportedVersion）',
      );
    }

    final notes = _map(rootMap['notes'], 'notes');
    final items = _map(rootMap['items'], 'items');

    return VaultSchema(
      version: version,
      itinerary: _note(notes['itinerary'], 'notes.itinerary'),
      placeList: _note(notes['place_list'], 'notes.place_list'),
      dayItem: _item(items['day_item'], 'items.day_item', hasRoles: false),
      placeItem: _item(items['place_item'], 'items.place_item', hasRoles: true),
      folders: _folders(rootMap['folders']),
    );
  }

  NoteFolders _folders(Object? raw) {
    if (raw == null) return const NoteFolders();
    final map = _map(raw, 'folders');
    String? folder(NoteFolderKind kind) {
      final value = map[kind.yamlName];
      if (value == null) return null;
      final path = 'folders.${kind.yamlName}';
      if (value is! String) throw FormatException('$path：必須是文字');
      final problem = folderProblem(kind, value);
      if (problem != null) throw FormatException('$path：$problem');
      return cleanFolder(value);
    }

    return NoteFolders(
      itinerary: folder(NoteFolderKind.itinerary),
      places: folder(NoteFolderKind.places),
      wishlist: folder(NoteFolderKind.wishlist),
    );
  }

  /// 去掉前後空白與結尾的 `/`
  static String cleanFolder(String value) =>
      value.trim().replaceFirst(RegExp(r'/+$'), '');

  /// 資料夾寫法的問題；沒有問題為 null。只能是旅途資料夾底下、看得到的資料夾
  static String? folderProblem(NoteFolderKind kind, String value) {
    if (value.trim().startsWith('/')) return '要寫相對於旅途資料夾的路徑，開頭不加「/」';
    final folder = cleanFolder(value);
    if (folder.isEmpty) {
      // 待選行程靠資料夾認，放最上層會把其他筆記都算進去
      return kind == NoteFolderKind.wishlist ? '待選行程要有自己的資料夾' : null;
    }
    if (RegExp(r'[\\:*?"<>|\x00-\x1f]').hasMatch(folder)) {
      return '不可以包含 \\ : * ? " < > |，分隔用「/」';
    }
    for (final part in folder.split('/')) {
      if (part.trim().isEmpty) return '資料夾名稱不可以空白';
      if (part.startsWith('.')) return '不可以用「.」開頭的資料夾';
    }
    return null;
  }

  NoteSchema _note(Object? raw, String path) {
    final map = _map(raw, path);
    final sectionsRaw = _list(map['sections'], '$path.sections');
    if (sectionsRaw.isEmpty) {
      throw FormatException('$path.sections：至少要有一個區塊');
    }

    final sections = <SectionSchema>[];
    final seen = <String>{};
    for (var i = 0; i < sectionsRaw.length; i++) {
      final sectionPath = '$path.sections[$i]';
      final section = _map(sectionsRaw[i], sectionPath);
      final heading = _string(section['heading'], '$sectionPath.heading');
      if (!seen.add(heading)) {
        throw FormatException('$sectionPath.heading：標題重複「$heading」');
      }
      final itemsRef = section['items'];
      if (itemsRef != null && itemsRef != _expectedItems(path)) {
        throw FormatException(
          '$sectionPath.items：這種筆記的項目只能是「${_expectedItems(path)}」',
        );
      }
      final todosRef = section['todos'];
      if (todosRef != null && todosRef is! bool) {
        throw FormatException('$sectionPath.todos：必須是 true 或 false');
      }
      final todos = todosRef == true;
      if (todos) {
        if (!path.endsWith('itinerary')) {
          throw FormatException('$sectionPath.todos：只有行程筆記可以有待辦區塊');
        }
        if (itemsRef != null) {
          throw FormatException('$sectionPath：待辦區塊不能同時設定 items');
        }
        if (sections.any((s) => s.todos)) {
          throw FormatException('$sectionPath.todos：待辦區塊只能有一個');
        }
      }
      final staysRef = section['stays'];
      if (staysRef != null && staysRef is! bool) {
        throw FormatException('$sectionPath.stays：必須是 true 或 false');
      }
      final stays = staysRef == true;
      if (stays) {
        if (!path.endsWith('itinerary')) {
          throw FormatException('$sectionPath.stays：只有行程筆記可以有住宿區塊');
        }
        if (itemsRef != null || todos) {
          throw FormatException('$sectionPath：住宿區塊不能同時設定 items 或 todos');
        }
        if (sections.any((s) => s.stays)) {
          throw FormatException('$sectionPath.stays：住宿區塊只能有一個');
        }
      }
      final shoppingRef = section['shopping'];
      if (shoppingRef != null && shoppingRef is! bool) {
        throw FormatException('$sectionPath.shopping：必須是 true 或 false');
      }
      final shopping = shoppingRef == true;
      if (shopping) {
        if (!path.endsWith('itinerary')) {
          throw FormatException('$sectionPath.shopping：只有行程筆記可以有代購區塊');
        }
        if (itemsRef != null || todos || stays) {
          throw FormatException('$sectionPath：代購區塊不能同時設定 items、todos 或 stays');
        }
        if (sections.any((s) => s.shopping)) {
          throw FormatException('$sectionPath.shopping：代購區塊只能有一個');
        }
      }
      final transportRef = section['transport'];
      if (transportRef != null && transportRef is! bool) {
        throw FormatException('$sectionPath.transport：必須是 true 或 false');
      }
      final transport = transportRef == true;
      if (transport) {
        if (!path.endsWith('itinerary')) {
          throw FormatException('$sectionPath.transport：只有行程筆記可以有交通區塊');
        }
        if (itemsRef != null || todos || stays || shopping) {
          throw FormatException(
            '$sectionPath：交通區塊不能同時設定 items、todos、stays 或 shopping',
          );
        }
        if (sections.any((s) => s.transport)) {
          throw FormatException('$sectionPath.transport：交通區塊只能有一個');
        }
      }
      sections.add(
        SectionSchema(
          heading: heading,
          hasItems: itemsRef != null,
          todos: todos,
          stays: stays,
          shopping: shopping,
          transport: transport,
        ),
      );
    }
    if (!sections.any((s) => s.hasItems)) {
      throw FormatException(
        '$path.sections：至少要有一個區塊設定 items: ${_expectedItems(path)}',
      );
    }
    return NoteSchema(sections: sections);
  }

  String _expectedItems(String notePath) =>
      notePath.endsWith('itinerary') ? 'day_item' : 'place_item';

  ItemSchema _item(Object? raw, String path, {required bool hasRoles}) {
    final map = _map(raw, path);
    final header = _singleLine(map['header'], '$path.header');
    final headerKeys = _placeholderKeys(header, '$path.header');
    if (headerKeys.isEmpty) {
      throw FormatException('$path.header：標題至少要有一個 {key}');
    }

    final fieldsRaw = map['fields'] == null
        ? const <Object?>[]
        : _list(map['fields'], '$path.fields');
    final usedKeys = <String>{};
    final usedLabels = <String>{};
    void useKey(String key, String where) {
      if (!usedKeys.add(key)) {
        throw FormatException('$where：key「$key」重複');
      }
    }

    for (final key in headerKeys) {
      useKey(key, '$path.header');
    }

    final fields = <FieldSchema>[];
    for (var i = 0; i < fieldsRaw.length; i++) {
      final fieldPath = '$path.fields[$i]';
      final field = _map(fieldsRaw[i], fieldPath);
      final label = _singleLine(field['label'], '$fieldPath.label');
      if (!usedLabels.add(label)) {
        throw FormatException('$fieldPath.label：標籤重複「$label」');
      }
      final type = _fieldType(field['type'], '$fieldPath.type');

      final List<String> keys;
      if (type == FieldType.latlng) {
        if (field.containsKey('key')) {
          throw FormatException('$fieldPath：latlng 要用 keys（兩個），不是 key');
        }
        final keysRaw = _list(field['keys'], '$fieldPath.keys');
        if (keysRaw.length != 2) {
          throw FormatException('$fieldPath.keys：latlng 必須剛好兩個 key（緯度、經度）');
        }
        keys = [
          for (var k = 0; k < 2; k++)
            _keyName(keysRaw[k], '$fieldPath.keys[$k]'),
        ];
      } else {
        if (field.containsKey('keys')) {
          throw FormatException('$fieldPath：${type.name} 要用 key（一個），不是 keys');
        }
        keys = [_keyName(field['key'], '$fieldPath.key')];
      }
      for (final key in keys) {
        useKey(key, fieldPath);
      }

      String? unit;
      if (field['unit'] != null) {
        if (type != FieldType.number) {
          throw FormatException('$fieldPath.unit：只有 number 型別可以設定 unit');
        }
        unit = _singleLine(field['unit'], '$fieldPath.unit');
      }
      fields.add(FieldSchema(label: label, keys: keys, type: type, unit: unit));
    }

    if (hasRoles) {
      return ItemSchema(
        header: header,
        headerKeys: headerKeys,
        fields: fields,
        roles: _roles(
          map['roles'],
          '$path.roles',
          headerKeys: headerKeys,
          fields: fields,
        ),
      );
    }

    final day = _dayRoles(map['roles'], '$path.roles', headerKeys);
    return ItemSchema(
      header: header,
      headerKeys: headerKeys,
      fields: fields,
      dateKeys: day.date,
      weekdayKey: day.weekday,
      entryTime: _entryTime(map['entry_time'], '$path.entry_time'),
      expenses: _expenses(map['expenses'], '$path.expenses'),
    );
  }

  /// 花費的設定；整個區塊沒寫就是預設。`rate_to.rate` 必須是大於 0 的數字
  ExpenseSchema _expenses(Object? raw, String path) {
    if (raw == null) return ExpenseSchema.defaults;
    final map = _map(raw, path);
    final keyword = map['keyword'] == null
        ? ExpenseSchema.defaults.keyword
        : _singleLine(map['keyword'], '$path.keyword');
    if (RegExp(r'[:：\s]').hasMatch(keyword)) {
      throw FormatException('$path.keyword：不可以包含空白或冒號');
    }
    final unit = map['unit'] == null
        ? ExpenseSchema.defaults.unit
        : _singleLine(map['unit'], '$path.unit');
    var rateUnit = ExpenseSchema.defaults.rateUnit;
    // 寫了 expenses 區塊卻沒有 rate_to：不換算（整個區塊省略才用預設匯率）
    double? rate;
    if (map.containsKey('rate_to')) {
      final rateTo = map['rate_to'];
      if (rateTo == null) {
        rate = null;
      } else {
        final rateMap = _map(rateTo, '$path.rate_to');
        if (rateMap['unit'] != null) {
          rateUnit = _singleLine(rateMap['unit'], '$path.rate_to.unit');
        }
        final value = rateMap['rate'];
        if (value == null) {
          rate = null;
        } else if (value is num && value > 0) {
          rate = value.toDouble();
        } else {
          throw FormatException('$path.rate_to.rate：必須是大於 0 的數字');
        }
      }
    }
    var categories = ExpenseSchema.defaultCategories;
    if (map.containsKey('categories')) {
      final raw = map['categories'];
      if (raw == null) {
        categories = const [];
      } else if (raw is List) {
        categories = [
          for (final (i, c) in raw.indexed)
            _categoryName(c, '$path.categories[$i]'),
        ];
        if (categories.toSet().length != categories.length) {
          throw FormatException('$path.categories：分類名稱不可以重複');
        }
      } else {
        throw FormatException('$path.categories：必須是清單');
      }
    }
    return ExpenseSchema(
      keyword: keyword,
      unit: unit,
      rateUnit: rateUnit,
      rate: rate,
      categories: categories,
    );
  }

  /// 分類名稱：單行、不含空白與 `#`（它會寫成 `#分類` 接在品項後面）
  String _categoryName(Object? raw, String path) {
    final name = _singleLine(raw, path);
    if (RegExp(r'[\s#]').hasMatch(name)) {
      throw FormatException('$path：分類名稱不可以包含空白或 #');
    }
    return name;
  }

  /// 單日標題沒有 `roles.date` 時，標題有這三個 key 就當作日期
  static const _defaultDateKeys = (year: '年', month: '月', day: '日');
  static const _defaultWeekdayKey = '星期幾';

  /// 單日的角色：`date`（年、月、日三個 key）與 `weekday`（星期幾的 key）。
  /// 沒有寫時，標題剛好有 `{年}{月}{日}`、`{星期幾}` 就自動採用（不寫入檔案）。
  ({DayDateKeys? date, String? weekday}) _dayRoles(
    Object? raw,
    String path,
    List<String> headerKeys,
  ) {
    DayDateKeys? date;
    String? weekday;
    if (raw != null) {
      final map = _map(raw, path);
      for (final entry in map.entries) {
        final name = '${entry.key}';
        final rolePath = '$path.$name';
        switch (name) {
          case 'date':
            final list = _list(entry.value, rolePath);
            if (list.length != 3) {
              throw FormatException('$rolePath：必須剛好三個 key（年、月、日）');
            }
            final keys = [
              for (var k = 0; k < 3; k++)
                _headerKey(list[k], '$rolePath[$k]', headerKeys),
            ];
            if (keys.toSet().length != 3) {
              throw FormatException('$rolePath：年、月、日的 key 不可重複');
            }
            date = (year: keys[0], month: keys[1], day: keys[2]);
          case 'weekday':
            weekday = _headerKey(entry.value, rolePath, headerKeys);
          default:
            throw FormatException(
              '$rolePath：不支援的角色「$name」（目前支援：date, weekday）',
            );
        }
      }
    }
    if (date == null &&
        [
          _defaultDateKeys.year,
          _defaultDateKeys.month,
          _defaultDateKeys.day,
        ].every(headerKeys.contains)) {
      date = _defaultDateKeys;
    }
    if (weekday == null && headerKeys.contains(_defaultWeekdayKey)) {
      weekday = _defaultWeekdayKey;
    }
    if (date != null &&
        weekday != null &&
        {date.year, date.month, date.day}.contains(weekday)) {
      throw FormatException('$path.weekday：「$weekday」已經是日期的 key');
    }
    return (date: date, weekday: weekday);
  }

  /// 角色指到的 key 必須是標題行裡的 `{key}`
  String _headerKey(Object? raw, String path, List<String> headerKeys) {
    final key = _keyName(raw, path);
    if (!headerKeys.contains(key)) {
      throw FormatException('$path：「$key」不是標題行裡的 {key}');
    }
    return key;
  }

  /// 項目行首時間的寫入格式；沒寫就是預設
  /// `entry_time.separator` 不合規則的原因（接在位置或名稱後面）；合規為 null
  static String? entrySeparatorProblem(Object? separator) {
    if (separator is! String || separator.trim().isEmpty) {
      return '：必須是非空白的文字';
    }
    if (RegExp(r'[\r\n\d:：]').hasMatch(separator)) {
      return '：不可以包含換行、數字或冒號';
    }
    return null;
  }

  EntryTimeSchema _entryTime(Object? raw, String path) {
    if (raw == null) return EntryTimeSchema.defaults;
    final map = _map(raw, path);
    final format = map['format'];
    if (format != null && format != EntryTimeSchema.supportedFormat) {
      throw FormatException(
        '$path.format：目前只支援「${EntryTimeSchema.supportedFormat}」',
      );
    }
    final separator = map['separator'];
    if (separator == null) return EntryTimeSchema.defaults;
    // 不用 _string：分隔字串前後可以有空白（例如 " ~ "），不能被 trim 掉
    final problem = entrySeparatorProblem(separator);
    if (problem != null) throw FormatException('$path.separator$problem');
    return EntryTimeSchema(separator: separator as String);
  }

  /// 角色需要的來源與型別
  Map<ItemRole, List<String>> _roles(
    Object? raw,
    String path, {
    required List<String> headerKeys,
    required List<FieldSchema> fields,
  }) {
    if (raw == null) {
      throw FormatException('$path：缺少，至少要指定 name（哪個 key 是景點名稱）');
    }
    final map = _map(raw, path);

    FieldSchema? fieldOf(String key) {
      for (final field in fields) {
        if (field.keys.contains(key)) return field;
      }
      return null;
    }

    final roles = <ItemRole, List<String>>{};
    final usedBy = <String, ItemRole>{};
    for (final entry in map.entries) {
      final roleName = entry.key;
      final role = ItemRole.values
          .where((r) => r.yamlName == roleName)
          .firstOrNull;
      if (role == null) {
        final supported = ItemRole.values.map((r) => r.yamlName).join(', ');
        throw FormatException('$path：不支援的角色「$roleName」（目前支援：$supported）');
      }
      final rolePath = '$path.${role.yamlName}';

      final List<String> keys;
      if (role == ItemRole.coordinates) {
        final list = _list(entry.value, rolePath);
        if (list.length != 2) {
          throw FormatException('$rolePath：必須剛好兩個 key（緯度、經度）');
        }
        keys = [for (var i = 0; i < 2; i++) _keyName(list[i], '$rolePath[$i]')];
        final field = fieldOf(keys[0]);
        if (field == null ||
            field.type != FieldType.latlng ||
            field.keys[0] != keys[0] ||
            field.keys[1] != keys[1]) {
          throw FormatException('$rolePath：必須是某個 latlng 欄位的兩個 key（依序）');
        }
      } else {
        final key = _keyName(entry.value, rolePath);
        keys = [key];
        if (role == ItemRole.name) {
          if (!headerKeys.contains(key)) {
            throw FormatException('$rolePath：「$key」不是標題行裡的 {key}');
          }
        } else {
          final expected = _roleFieldType(role);
          final field = fieldOf(key);
          if (field == null) {
            throw FormatException('$rolePath：找不到 key「$key」的欄位');
          }
          if (field.type != expected) {
            throw FormatException(
              '$rolePath：「$key」是 ${field.type.name} 欄位，這個角色需要 ${expected.name}',
            );
          }
        }
      }

      for (final key in keys) {
        final other = usedBy[key];
        if (other != null) {
          throw FormatException(
            '$rolePath：key「$key」已經被角色「${other.yamlName}」使用',
          );
        }
        usedBy[key] = role;
      }
      roles[role] = keys;
    }

    if (!roles.containsKey(ItemRole.name)) {
      throw FormatException('$path：必須指定 name（哪個 key 是景點名稱）');
    }
    return roles;
  }

  FieldType _roleFieldType(ItemRole role) => switch (role) {
    ItemRole.mapsUrl => FieldType.link,
    ItemRole.budget => FieldType.number,
    ItemRole.reserved => FieldType.checkbox,
    ItemRole.address ||
    ItemRole.placeId ||
    ItemRole.closedDays ||
    ItemRole.note => FieldType.text,
    ItemRole.name || ItemRole.coordinates => throw StateError('不是欄位角色'),
  };

  FieldType _fieldType(Object? raw, String path) {
    final name = _string(raw, path);
    for (final type in FieldType.values) {
      if (type.name == name) return type;
    }
    final supported = FieldType.values.map((t) => t.name).join(', ');
    throw FormatException('$path：不支援的型別「$name」（目前支援：$supported）');
  }

  /// 取出標題中的 `{key}`，並確認沒有殘留的大括號
  List<String> _placeholderKeys(String text, String path) {
    final keys = <String>[];
    for (final match in placeholderPattern.allMatches(text)) {
      final key = match.group(1)!.trim();
      if (key.isEmpty) {
        throw FormatException('$path：不可以有空的 {}');
      }
      keys.add(key);
    }
    final rest = text.replaceAll(placeholderPattern, '');
    if (rest.contains('{') || rest.contains('}')) {
      throw FormatException('$path：大括號沒有成對');
    }
    return keys;
  }

  String _keyName(Object? raw, String path) {
    final key = _string(raw, path);
    if (key.contains('{') || key.contains('}')) {
      throw FormatException('$path：key 不可包含大括號');
    }
    return key;
  }

  Map<dynamic, dynamic> _map(Object? raw, String path) {
    if (raw is Map) return raw;
    throw FormatException('$path：必須是一組 key: value');
  }

  List<dynamic> _list(Object? raw, String path) {
    if (raw is List) return raw;
    throw FormatException('$path：必須是清單');
  }

  String _string(Object? raw, String path) {
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    throw FormatException('$path：必須是非空白的文字');
  }

  String _singleLine(Object? raw, String path) {
    final text = _string(raw, path);
    if (text.contains('\n')) {
      throw FormatException('$path：不可以換行');
    }
    return text;
  }
}

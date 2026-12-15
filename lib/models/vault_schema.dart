import 'package:flutter/foundation.dart';

/// 欄位型別。目前只包含與舊版模板等價所需的型別，其餘型別之後再加入。
enum FieldType {
  /// 單行文字
  text,

  /// 連結（網址或 wikilink）
  link,

  /// 同一行的兩個數字：`緯度, 經度`
  latlng,

  /// 數字（檔案只存數值，單位寫在 schema 的 `unit`，僅供顯示）
  number,

  /// 核取方塊：`- [ ] 標籤` / `- [x] 標籤`。解析值為 `x`（已勾選）或空字串
  checkbox,
}

/// 景點項目裡的「角色」：UI 與地圖等功能靠角色取值，不依賴 key 的名稱。
/// 在 schema.yml 的 `roles:` 把角色對應到實際的 key。
enum ItemRole {
  /// 景點名稱（標題行裡的 key，必填）
  name('name'),

  /// Google Maps 連結（link 欄位）
  mapsUrl('maps_url'),

  /// 地址（text 欄位）
  address('address'),

  /// 座標（latlng 欄位，兩個 key：緯度、經度）
  coordinates('coordinates'),

  /// Google 的 place id（text 欄位）
  placeId('place_id'),

  /// 預算（number 欄位）
  budget('budget'),

  /// 是否已預約（checkbox 欄位）
  reserved('reserved'),

  /// 備註（text 欄位）
  note('note');

  /// 在 schema.yml 裡的寫法
  final String yamlName;
  const ItemRole(this.yamlName);
}

/// 單日項目標題裡年、月、日三個欄位的 key
typedef DayDateKeys = ({String year, String month, String day});

/// 單日項目裡「項目行首時間」的寫入格式（`entry_time`）。
///
/// 只管新寫入時用的格式；解析寬鬆，改既有行時沿用該行自己的寫法，都不依賴它。
@immutable
class EntryTimeSchema {
  /// 時間範圍裡開始與結束之間的字串（可含空白，例如 ` ~ `）
  final String separator;

  const EntryTimeSchema({this.separator = '-'});

  /// schema 沒有寫 `entry_time` 時的預設
  static const EntryTimeSchema defaults = EntryTimeSchema();

  /// 目前唯一支援的格式：24 小時制、補零、半形冒號
  static const String supportedFormat = 'HH:mm';
}

/// 項目（單日、景點）裡的一個欄位行，例如 `- 網址：{{網址}}`
@immutable
class FieldSchema {
  /// 檔案中顯示的標籤文字（例如「網址」）
  final String label;

  /// 解析後資料使用的 key。`latlng` 有兩個（緯度、經度），其餘只有一個。
  final List<String> keys;
  final FieldType type;

  /// 數字欄位的顯示單位（例如「円」），不寫入檔案
  final String? unit;

  const FieldSchema({
    required this.label,
    required this.keys,
    required this.type,
    this.unit,
  });
}

/// 一種項目的格式：標題行加上固定順序的欄位行
@immutable
class ItemSchema {
  /// 標題行，以 `{key}` 標記資料欄位，例如 `### {景點名稱}`
  final String header;

  /// 標題行中出現的 key（依出現順序）
  final List<String> headerKeys;
  final List<FieldSchema> fields;

  /// 角色對應的 key。`coordinates` 有兩個（緯度、經度），其餘一個。
  final Map<ItemRole, List<String>> roles;

  /// 單日項目：年、月、日的 key。標題沒有可用的日期欄位時為 null
  /// （`roles.date` 明確指定，或標題有 `{年}{月}{日}` 時自動推導）。
  final DayDateKeys? dateKeys;

  /// 單日項目：標題裡星期幾的 key，由日期推得（`roles.weekday` 明確指定，
  /// 或標題有 `{星期幾}` 時自動推導）。沒有就是 null。
  final String? weekdayKey;

  /// 單日項目：項目行首時間的寫入格式
  final EntryTimeSchema entryTime;

  const ItemSchema({
    required this.header,
    required this.headerKeys,
    required this.fields,
    this.roles = const {},
    this.dateKeys,
    this.weekdayKey,
    this.entryTime = EntryTimeSchema.defaults,
  });
}

/// 筆記裡的一個 H2 區塊
@immutable
class SectionSchema {
  /// H2 標題文字（不含 `## `）
  final String heading;

  /// 是否包含可重複的項目；否則是自由文字區塊
  final bool hasItems;

  /// 是否是待辦區塊：內容是 `- [ ]`／`- [x]` 待辦清單（`todos: true`）。
  /// 與 [hasItems] 互斥；一種筆記最多一個。
  final bool todos;

  /// 是否是住宿區塊（`stays: true`）：最上層項目是住宿，底下縮排 `入住：`、`取消期限：` 等欄位。
  /// 與 [hasItems]、[todos] 互斥；一種筆記最多一個。
  final bool stays;

  const SectionSchema({
    required this.heading,
    required this.hasItems,
    this.todos = false,
    this.stays = false,
  });
}

/// 一種筆記（行程、景點清單）的區塊結構
@immutable
class NoteSchema {
  final List<SectionSchema> sections;

  const NoteSchema({required this.sections});

  /// 待辦區塊的標題；這種筆記沒有待辦區塊為 null
  String? get todoHeading =>
      sections.where((s) => s.todos).map((s) => s.heading).firstOrNull;

  /// 住宿區塊的標題：有 `stays: true` 的區塊；舊的 `schema.yml` 沒寫時，
  /// 退回標題含「住宿」的自由文字區塊。沒有就是 null。
  String? get stayHeading {
    final flagged = sections.where((s) => s.stays).map((s) => s.heading);
    if (flagged.isNotEmpty) return flagged.first;
    return sections
        .where((s) => !s.hasItems && !s.todos && s.heading.contains('住宿'))
        .map((s) => s.heading)
        .firstOrNull;
  }
}

/// 旅途資料夾的完整 schema（對應 `schema.yml`）
@immutable
class VaultSchema {
  final int version;
  final NoteSchema itinerary;
  final NoteSchema placeList;
  final ItemSchema dayItem;
  final ItemSchema placeItem;

  const VaultSchema({
    required this.version,
    required this.itinerary,
    required this.placeList,
    required this.dayItem,
    required this.placeItem,
  });
}

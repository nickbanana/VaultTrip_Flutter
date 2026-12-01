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

  const ItemSchema({
    required this.header,
    required this.headerKeys,
    required this.fields,
    this.roles = const {},
  });
}

/// 筆記裡的一個 H2 區塊
@immutable
class SectionSchema {
  /// H2 標題文字（不含 `## `）
  final String heading;

  /// 是否包含可重複的項目；否則是自由文字區塊
  final bool hasItems;

  const SectionSchema({required this.heading, required this.hasItems});
}

/// 一種筆記（行程、景點清單）的區塊結構
@immutable
class NoteSchema {
  final List<SectionSchema> sections;

  const NoteSchema({required this.sections});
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

import 'package:vault_trip/providers/schema_provider.dart' show schemaFileName;
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 剛選好的旅途資料夾是什麼狀況
enum FolderKind {
  /// 沒有任何（非隱藏）檔案：可以建立 schema 與範例
  empty,

  /// 已有內容，但沒有 schema.yml：目前使用內建 schema
  noSchema,

  /// 已有 schema.yml
  hasSchema,
}

/// 檢查資料夾。隱藏的檔案與資料夾（例如 `.obsidian`、`.stversions`）不算內容。
Future<FolderKind> inspectFolder(VaultStorage storage) async {
  if (await storage.exists(schemaFileName)) return FolderKind.hasSchema;
  final files = await storage.listFilesRecursive('', false);
  return files.isEmpty ? FolderKind.empty : FolderKind.noSchema;
}

const _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

String _two(int n) => n.toString().padLeft(2, '0');

/// 範例行程：從 [start] 起連續兩天。標題格式與內建 schema 一致。
String sampleItinerary(DateTime start) {
  String day(DateTime d) =>
      '### 📆 ${d.year}/${_two(d.month)}/${_two(d.day)}（${_weekdays[d.weekday - 1]}）';
  final second = DateTime(start.year, start.month, start.day + 1);
  return '''## 📋 行程概要

${day(start)}

- 上午抵達，先把行李寄放在 [[範例景點#示範飯店]]
- 下午逛 [[範例景點#示範神社]]
- 晚餐後回飯店休息

${day(second)}

- 早餐後出發，中午前回到飯店取行李
- 搭車前往下一站

## ✈️ 航班資訊

- 無

## 🚇 交通安排

- 這份是範例，請改成你自己的行程

## 🛏️ 住宿

- 示範飯店（含早餐，已預約）

## 🛍️ 購物/代購事項

## 📎 備註
''';
}

/// 範例景點清單：包含預算與已預約欄位
String samplePlaces() => '''## 🏨 住宿


### 示範飯店
- 網址：https://www.google.com/maps/search/?api=1&query=35.0001000,139.0001000
- 地址：日本〒000-0001 Sample Prefecture, Sample City, 1−2−3
- 經緯度：35.0001000, 139.0001000
- 地圖ID：
- 預算：12000
- [x] 已預約
- 備註：含早餐


## 🗺️ 周邊地點


### 示範神社
- 網址：https://www.google.com/maps/search/?api=1&query=35.0020000,139.0030000
- 地址：日本〒000-0002 Sample Prefecture, Sample City, 4−5−6
- 經緯度：35.0020000, 139.0030000
- 地圖ID：
- 預算：
- [ ] 已預約
- 備註：御朱印，早上人少


## 📝 備註
''';

const sampleItineraryPath = '01_行程/範例行程.md';
const samplePlacesPath = '04_景點筆記/範例景點.md';

/// 在空資料夾建立 schema.yml 與範例筆記，回傳實際建立的路徑。
/// 一律用「不覆蓋」的方式寫入，已存在的檔案不會被動到。
Future<List<String>> createTripScaffold(
  VaultStorage storage, {
  required String schemaSource,
  required DateTime now,
}) async {
  final start = DateTime(now.year, now.month, now.day + 7);
  final files = {
    schemaFileName: schemaSource,
    sampleItineraryPath: sampleItinerary(start),
    samplePlacesPath: samplePlaces(),
  };
  final created = <String>[];
  for (final entry in files.entries) {
    if (await storage.createIfMissing(entry.key, entry.value)) {
      created.add(entry.key);
    }
  }
  return created;
}

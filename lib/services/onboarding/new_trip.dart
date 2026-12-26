import 'package:flutter/foundation.dart';

import '../../models/budget.dart' show budgetUnit;
import '../../models/vault_schema.dart';
import '../../providers/schema_provider.dart' show schemaFileName;
import '../itinerary/note_shopping.dart' show defaultShoppingNotePath;
import '../itinerary/shopping_migration.dart' show newShoppingNoteContent;
import '../itinerary/wishlist_return.dart'
    show defaultWishlistFolder, safeFileStem;
import '../schema/schema_loader.dart';
import '../schema/schema_text_editor.dart';
import '../storage/new_note.dart';
import '../storage/place_list_creator.dart';
import '../storage/vault_storage.dart';

/// 新旅途放行程、景點清單的資料夾
const String newTripItineraryFolder = '行程';
const String newTripPlacesFolder = '景點';

/// 一趟最多幾天；避免選錯年份建出幾百個檔案
const int maxTripDays = 90;

/// 建立旅途表單的內容
@immutable
class NewTrip {
  final DateTime start;
  final DateTime end;

  /// 要去的區域，一區一份景點清單（[parseRegions] 的結果）
  final List<String> regions;

  /// 花費的貨幣與換算成的貨幣（schema 裡顯示用的文字）
  final String unit;
  final String rateUnit;

  /// 1 [unit] 等於幾 [rateUnit]；null 是先不換算
  final double? rate;

  /// 一天一份；false 是整趟寫在同一份 `行程-<name>.md`
  final bool oneFilePerDay;
  final String name;

  const NewTrip({
    required this.start,
    required this.end,
    this.regions = const [],
    this.unit = '円',
    this.rateUnit = '台幣',
    this.rate,
    this.oneFilePerDay = true,
    this.name = '',
  });
}

/// [start] 到 [end]（含）的每一天
List<DateTime> tripDays(DateTime start, DateTime end) => [
  for (
    var d = DateTime(start.year, start.month, start.day);
    !d.isAfter(end);
    d = DateTime(d.year, d.month, d.day + 1)
  )
    d,
];

/// 把「東京、箱根」拆成區域：頓號、逗號或空白分開，重複的只算一次；
/// 自己先寫了「景點-」的拿掉，檔名才不會重複
List<String> parseRegions(String text) => {
  for (final part in text.split(RegExp(r'[、，,\s]+')))
    if (part.replaceFirst(RegExp(r'^景點[-－]?'), '') case final name
        when name.isNotEmpty)
      name,
}.toList();

/// 不能當檔名的區域或名稱的說明；沒有問題為 null
String? nameProblem(String name) =>
    name.startsWith('.') || name.contains(RegExp(r'[\\/:*?"<>|]'))
    ? '「$name」不能當檔名，不可以包含 \\ / : * ? " < > |，開頭也不能是「.」'
    : null;

/// 依表單改內建的 schema：幣別、匯率、預算的單位，並寫上 `folders`。其他字元不動。
String newTripSchema(String source, NewTrip trip) {
  String one(String text, RegExp pattern, String Function(Match m) replace) {
    if (pattern.allMatches(text).length != 1) {
      throw StateError('內建 schema 的寫法和預期不同：${pattern.pattern}');
    }
    return text.replaceFirstMapped(pattern, replace);
  }

  final unit = yamlDoubleQuoted(trip.unit);
  var text = one(
    source,
    RegExp(r'(\n    expenses:\r?\n(?:      .*\r?\n)*?      unit: )[^\r\n]*'),
    (m) => '${m[1]}$unit',
  );
  text = one(
    text,
    RegExp(
      r'(\n        key: 預算\r?\n        type: number\r?\n        unit: )[^\r\n]*',
    ),
    (m) => '${m[1]}$unit',
  );
  final rate = trip.unit == trip.rateUnit ? null : trip.rate;
  text = one(
    text,
    RegExp(
      r'\n      rate_to:(\r?\n)        unit: [^\r\n]*\r?\n        rate: [^\r\n]*',
    ),
    (m) => trip.unit == trip.rateUnit
        ? ''
        : '\n      rate_to:${m[1]}        unit: ${yamlDoubleQuoted(trip.rateUnit)}'
              '${rate == null ? '' : '${m[1]}        rate: $rate'}',
  );
  text = one(
    text,
    RegExp(
      r'\n# folders:(\r?\n)#   itinerary: .*\r?\n#   places: .*\r?\n#   wishlist: [^\r\n]*',
    ),
    (m) => [
      '\nfolders:',
      '  itinerary: ${yamlDoubleQuoted(newTripItineraryFolder)}',
      '  places: ${yamlDoubleQuoted(newTripPlacesFolder)}',
      '  wishlist: ${yamlDoubleQuoted(defaultWishlistFolder)}',
    ].join(m[1]!),
  );

  final schema = SchemaLoader().parse(text);
  final expenses = schema.dayItem.expenses;
  if (expenses.unit != trip.unit ||
      expenses.rate != rate ||
      (trip.unit != trip.rateUnit && expenses.rateUnit != trip.rateUnit) ||
      budgetUnit(schema.placeItem) != trip.unit ||
      schema.folders.itinerary != newTripItineraryFolder) {
    throw StateError('產生的 schema.yml 和填的不同');
  }
  return text;
}

/// 要建立的檔案：路徑 → 內容，依建立的順序。預覽與實際建立都用這一份。
Map<String, String> newTripFiles(String builtInSchema, NewTrip trip) {
  final schemaText = newTripSchema(builtInSchema, trip);
  final VaultSchema schema = SchemaLoader().parse(schemaText);
  final days = tripDays(trip.start, trip.end);
  return {
    schemaFileName: schemaText,
    for (final region in trip.regions)
      '$newTripPlacesFolder/景點-$region.md': newPlaceListContent(
        '景點-$region',
        schema,
      ),
    defaultShoppingNotePath: newShoppingNoteContent(schema),
    if (trip.oneFilePerDay)
      for (final day in days)
        '$newTripItineraryFolder/${itineraryStem(day)}.md': itineraryContentFor(
          schema,
          [day],
        )
    else
      '$newTripItineraryFolder/${safeFileStem('行程-${trip.name.trim()}')}.md':
          itineraryContentFor(schema, days),
  };
}

/// 建立到一半失敗：[done] 個已經在，[path] 沒建成
class TripCreationException implements Exception {
  final int done;
  final String path;
  final Object cause;
  const TripCreationException(this.done, this.path, this.cause);

  @override
  String toString() => '「$path」沒有建立成功（已有 $done 個檔案）：$cause';
}

/// 建立 [files]，已經有的略過、不覆蓋。失敗丟 [TripCreationException]，再呼叫一次會補完。
Future<void> createTripFiles(
  VaultStorage storage,
  Map<String, String> files, {
  void Function(int done)? onProgress,
}) async {
  var done = 0;
  for (final MapEntry(key: path, value: content) in files.entries) {
    try {
      await storage.createIfMissing(path, content);
    } catch (e) {
      throw TripCreationException(done, path, e);
    }
    onProgress?.call(++done);
  }
}

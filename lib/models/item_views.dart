import 'vault_schema.dart';
import '../services/maps_url.dart';
import '../services/schema/schema_parser.dart';

/// 經緯度
typedef GeoPoint = ({double latitude, double longitude});

/// 景點項目的「角色視圖」：UI 與地圖透過角色取值，
/// 不需要知道 schema 把資料放在哪個 key（中文或英文都可以）。
class PlaceItemView {
  final ItemSchema schema;

  /// 解析器產生的原始資料（key 依 schema）
  final Map<String, dynamic> data;

  const PlaceItemView(this.schema, this.data);

  String? _text(ItemRole role) {
    final keys = schema.roles[role];
    if (keys == null) return null;
    return data[keys.first]?.toString();
  }

  /// 景點名稱；資料缺漏時為 null
  String? get name => _text(ItemRole.name);

  /// Google Maps 連結（可能是 markdown 連結格式，原樣回傳）
  String? get mapsUrl => _text(ItemRole.mapsUrl);
  String? get address => _text(ItemRole.address);
  String? get placeId => _text(ItemRole.placeId);
  String? get note => _text(ItemRole.note);

  /// 預算（檔案裡的數值文字，不含單位）
  String? get budget => _text(ItemRole.budget);

  /// 預約核取方塊是否已勾選（`x` 或 `X`）
  bool get reserved => _text(ItemRole.reserved)?.trim().toLowerCase() == 'x';

  /// 項目標題底下、不屬於任何欄位的自由文字
  String? get content => data[SchemaParser.itemContentKey]?.toString();

  /// 由座標角色解析出的經緯度；缺漏或不是數字時為 null
  GeoPoint? get coordinates {
    final keys = schema.roles[ItemRole.coordinates];
    if (keys == null) return null;
    final lat = double.tryParse(data[keys[0]]?.toString().trim() ?? '');
    final lng = double.tryParse(data[keys[1]]?.toString().trim() ?? '');
    if (lat == null || lng == null) return null;
    return (latitude: lat, longitude: lng);
  }

  /// 從 Google 地圖連結取得經緯度（沒有座標欄位時的備援），支援的格式見 [parseMapsUrlCoordinates]
  GeoPoint? get coordinatesFromMapsUrl {
    final url = mapsUrl;
    return url == null ? null : parseMapsUrlCoordinates(url);
  }

  /// Google 地圖導航連結（預設大眾運輸）：優先用座標與地圖 ID，沒有就用名稱搜尋；
  /// 什麼都沒有時為 null。
  Uri? get directionsUri => googleMapsDirectionsUri(
    coordinates: coordinates ?? coordinatesFromMapsUrl,
    placeId: placeId,
    name: name,
    address: address,
  );
}

/// 單日項目的視圖
class DayItemView {
  final ItemSchema schema;
  final Map<String, dynamic> data;

  const DayItemView(this.schema, this.data);

  static final RegExp _placeholder = RegExp(r'\{([^{}]*)\}');

  /// 依 schema 的標題格式組出標題行，例如 `### 📆 2025/03/01（六）`；
  /// 缺資料的欄位以 `?` 代替。
  String get title => schema.header.replaceAllMapped(
    _placeholder,
    (m) => data[m.group(1)!.trim()]?.toString() ?? '?',
  );

  /// 日期標題底下的自由文字
  String? get content => data[SchemaParser.itemContentKey] as String?;

  /// 由日期角色（schema 的 `roles.date`，或標題的 `{年}{月}{日}`）解析出的日期；
  /// 沒有日期角色、缺漏或不是合法日期（例如 2/30）時為 null。
  DateTime? get date {
    final keys = schema.dateKeys;
    if (keys == null) return null;
    int? number(String key) => int.tryParse('${data[key] ?? ''}'.trim());
    final year = number(keys.year);
    final month = number(keys.month);
    final day = number(keys.day);
    if (year == null || month == null || day == null) return null;
    final date = DateTime(year, month, day);
    // DateTime 會把 2/30 進位成 3/2；進位過就當讀不出來
    return date.year == year && date.month == month && date.day == day
        ? date
        : null;
  }
}

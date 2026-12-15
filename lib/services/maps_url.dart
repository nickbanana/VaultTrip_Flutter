/// 從 Google 地圖連結取出經緯度。支援（依優先順序）：
///
/// 1. `!3d緯度!4d經度`：地點本身的座標（分享連結的 data 參數）
/// 2. `?q=緯度,經度`、`?query=緯度,經度`（含 `%2C`）
/// 3. `/maps/search/緯度,+經度`：長按圖釘分享的網址
/// 4. `/@緯度,經度,縮放`：目前地圖視窗中心，是最後的備援
///
/// 連結可以是 Markdown 的 `[文字](網址)`；找不到座標時回傳 null。
({double latitude, double longitude})? parseMapsUrlCoordinates(String url) {
  const number = r'(-?\d+(?:\.\d+)?)';
  final patterns = [
    RegExp('!3d$number!4d$number'),
    RegExp('[?&](?:q|query)=$number(?:,|%2C)$number', caseSensitive: false),
    // 長按圖釘分享的網址
    RegExp('/maps/search/$number,(?:\\+|%20)*$number'),
    RegExp('/@$number,$number'),
  ];
  for (final pattern in patterns) {
    final match = pattern.firstMatch(url);
    if (match == null) continue;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null) continue;
    if (lat.abs() > 90 || lng.abs() > 180) continue;
    return (latitude: lat, longitude: lng);
  }
  return null;
}

/// Google 地圖「導航」連結（Maps URLs 的 `dir` 動作）。
///
/// 目的地依序用：座標、名稱（加地址更準）。有 [placeId] 時一併帶上，
/// Google 地圖會用它對到正確的店家（這個參數必須搭配 destination）。
/// 都沒有時回傳 null。
///
/// [travelMode] 預設 `transit`（大眾運輸，日本旅途最常用）；
/// 其他可用 `driving`、`walking`、`bicycling`。
Uri? googleMapsDirectionsUri({
  ({double latitude, double longitude})? coordinates,
  String? placeId,
  String? name,
  String? address,
  String travelMode = 'transit',
}) {
  String? clean(String? text) {
    final trimmed = text?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  final id = clean(placeId);
  final nameText = clean(name);
  final addressText = clean(address);
  final String? destination;
  if (coordinates != null) {
    destination = '${coordinates.latitude},${coordinates.longitude}';
  } else if (nameText != null || addressText != null) {
    destination = [nameText, addressText].whereType<String>().join(' ');
  } else {
    destination = null;
  }
  if (destination == null) return null;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': destination,
    'destination_place_id': ?id,
    'travelmode': travelMode,
  });
}

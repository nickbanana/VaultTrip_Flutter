/// 從 Google 地圖連結取出經緯度。支援（依優先順序）：
///
/// 1. `!3d緯度!4d經度`：地點本身的座標（分享連結的 data 參數）
/// 2. `?q=緯度,經度`、`?query=緯度,經度`（含 `%2C`）
/// 3. `/@緯度,經度,縮放`：目前地圖視窗中心，是最後的備援
///
/// 連結可以是 Markdown 的 `[文字](網址)`；找不到座標時回傳 null。
({double latitude, double longitude})? parseMapsUrlCoordinates(String url) {
  const number = r'(-?\d+(?:\.\d+)?)';
  final patterns = [
    RegExp('!3d$number!4d$number'),
    RegExp('[?&](?:q|query)=$number(?:,|%2C)$number', caseSensitive: false),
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

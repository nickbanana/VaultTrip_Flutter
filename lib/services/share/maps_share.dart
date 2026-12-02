/// Google 地圖分享文字與網址的解析（純 Dart）。
library;

const _hosts = {
  'maps.app.goo.gl',
  'google.com',
  'www.google.com',
  'maps.google.com',
  'www.google.co.jp',
  'maps.google.co.jp',
  'www.google.com.tw',
  'maps.google.com.tw',
};

/// 只信任 `https` 的 Google 網域
bool isGoogleMapsHost(Uri url) =>
    url.scheme == 'https' && _hosts.contains(url.host);

/// 分享文字裡的第一個網址；不是支援的 Google 地圖網址回傳 null
Uri? findMapsUrl(String sharedText) {
  final match = RegExp(r'https?://\S+').firstMatch(sharedText);
  final url = match == null ? null : Uri.tryParse(match.group(0)!);
  if (url == null || !isGoogleMapsHost(url)) return null;
  final isMaps =
      url.host == 'maps.app.goo.gl' ||
      url.host.startsWith('maps.') ||
      url.path.startsWith('/maps');
  return isMaps ? url : null;
}

typedef SharedPlace = ({String? name, String? latitude, String? longitude});

/// 從展開後的地圖網址取名稱與地點座標。
///
/// 刻意不使用 `@緯度,經度`：那是分享當時的畫面中心，不是地點。
SharedPlace parseSharedPlace(Uri longUrl) {
  const number = r'(-?\d+(?:\.\d+)?)';
  final text = longUrl.toString();
  final match =
      RegExp('!3d$number!4d$number').firstMatch(text) ??
      RegExp('/maps/search/$number,(?:\\+|%20)*$number').firstMatch(text) ??
      RegExp('[?&]q=$number(?:,|%2C)(?:\\+|%20)*$number').firstMatch(text);
  var latitude = match?.group(1);
  var longitude = match?.group(2);
  if (latitude != null &&
      (double.parse(latitude).abs() > 90 ||
          double.parse(longitude!).abs() > 180)) {
    latitude = longitude = null;
  }
  return (name: _placeName(longUrl), latitude: latitude, longitude: longitude);
}

/// `?q=名稱,+地址` 的名稱部分；q 是座標時沒有名稱
String? _queryName(Uri url) {
  final raw = RegExp(r'(?:^|&)q=([^&]+)').firstMatch(url.query)?.group(1);
  if (raw == null) return null;
  final name = _decode(raw).split(',').first;
  return RegExp(r'^\s*-?\d+(\.\d+)?\s*$').hasMatch(name) ? null : name;
}

String _decode(String raw) {
  final text = raw.replaceAll('+', ' ');
  try {
    return Uri.decodeComponent(text);
  } catch (_) {
    // 編碼壞掉就保留原字串，讓使用者自己改
    return text;
  }
}

String? _placeName(Uri url) {
  final raw = RegExp(r'/maps/place/([^/]+)').firstMatch(url.path)?.group(1);
  var name = raw != null ? _decode(raw) : _queryName(url);
  if (name == null) return null;
  // 名稱會寫進標題行：不能換行，也不能自帶 #
  name = name
      .replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ')
      .replaceFirst(RegExp(r'^[#\s]+'), '')
      .trim();
  return name.isEmpty ? null : name;
}

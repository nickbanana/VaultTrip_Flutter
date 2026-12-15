/// Tabelog 分享文字的解析（純 Dart）。
///
/// 分享出來的文字是「店名＋換行＋網址」，例如：
/// `網元料理 德造丸 本店\nhttps://tabelog.com/tw/shizuoka/A2205/A220503/22000227/`
library;

typedef TabelogShare = ({String? name, Uri url});

const _hosts = {'tabelog.com', 'www.tabelog.com', 's.tabelog.com'};

/// 只信任 `https` 的 Tabelog 網域
bool isTabelogHost(Uri url) =>
    url.scheme == 'https' && _hosts.contains(url.host);

/// 不是 `https` 的 Tabelog 網址回傳 null；名稱取自網址前面的文字
TabelogShare? parseTabelogShare(String sharedText) {
  final match = RegExp(r'https?://\S+').firstMatch(sharedText);
  final url = match == null ? null : Uri.tryParse(match.group(0)!);
  if (match == null || url == null || !isTabelogHost(url)) return null;
  // 名稱會寫進標題行：不能換行，也不能自帶 #
  final name = sharedText
      .substring(0, match.start)
      .replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ')
      .replaceFirst(RegExp(r'^[#\s]+'), '')
      .trim();
  return (name: name.isEmpty ? null : name, url: url);
}

/// 食べログ app（Tabelog 旅客版）的深層連結：`tabelog-tourists://rstdtl/{ID}/top/`。
///
/// 店家網址 `https://s.tabelog.com/tw/shizuoka/A2205/A220503/22000227/` 的
/// 最後一段數字就是店家 ID；`s.`／`www.`、有沒有語系路徑都可以。
/// 不是 Tabelog 店家網址就回傳 null。
Uri? tabelogAppUri(Uri url) {
  if (!isTabelogHost(url)) return null;
  final id = url.pathSegments.lastWhere(
    (s) => RegExp(r'^\d{6,}$').hasMatch(s),
    orElse: () => '',
  );
  return id.isEmpty ? null : Uri.parse('tabelog-tourists://rstdtl/$id/top/');
}

typedef TabelogCoordinates = ({String latitude, String longitude});

/// 從店家頁面 HTML 的 JSON-LD（`GeoCoordinates`）取座標；找不到或超出範圍回傳 null
TabelogCoordinates? parseTabelogCoordinates(String html) {
  const number = r'(-?\d+(?:\.\d+)?)';
  final match = RegExp(
    '"GeoCoordinates"\\s*,\\s*"latitude"\\s*:\\s*$number'
    '\\s*,\\s*"longitude"\\s*:\\s*$number',
  ).firstMatch(html);
  if (match == null) return null;
  final latitude = match.group(1)!;
  final longitude = match.group(2)!;
  if (double.parse(latitude).abs() > 90 ||
      double.parse(longitude).abs() > 180) {
    return null;
  }
  return (latitude: latitude, longitude: longitude);
}

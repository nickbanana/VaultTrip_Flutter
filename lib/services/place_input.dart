import 'maps_url.dart';

final _plainCoordinates = RegExp(
  r'^[(（]?\s*(-?\d+(?:\.\d+)?)\s*[,，]\s*(-?\d+(?:\.\d+)?)\s*[)）]?$',
);

/// 解析座標輸入框：`緯度, 經度`，或含有 Google 地圖網址（含座標）的文字。
/// 直接輸入的座標保留原字串；認不出來回傳 null。
({String latitude, String longitude})? parseCoordinateInput(String input) {
  final text = input.trim();
  final plain = _plainCoordinates.firstMatch(text);
  if (plain != null) {
    final lat = double.parse(plain.group(1)!);
    final lng = double.parse(plain.group(2)!);
    if (lat.abs() > 90 || lng.abs() > 180) return null;
    return (latitude: plain.group(1)!, longitude: plain.group(2)!);
  }
  final fromUrl = parseMapsUrlCoordinates(text);
  if (fromUrl == null) return null;
  return (
    latitude: fromUrl.latitude.toString(),
    longitude: fromUrl.longitude.toString(),
  );
}

/// 連結欄位的內容：貼上分享的整段文字時只留網址。
/// Markdown 連結、wikilink 與不含網址的文字原樣保留。
///
/// 單行輸入框會直接刪掉換行，所以網址前面可能緊貼著名稱。
String cleanLinkInput(String input) {
  final text = input.trim();
  if (text.startsWith('[')) return text;
  return RegExp(r'https?://\S+').firstMatch(text)?.group(0) ?? text;
}

/// 網址裡的 `query_place_id`；沒有回傳 null
String? placeIdFromUrl(String input) =>
    RegExp(r'[?&]query_place_id=([A-Za-z0-9_-]+)').firstMatch(input)?.group(1);

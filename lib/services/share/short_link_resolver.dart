import 'dart:io';

import 'maps_share.dart';

/// 取得一次轉址的目標（`Location`）；沒有轉址回傳 null
typedef RedirectFetcher = Future<String?> Function(Uri url);

const _maxRedirects = 5;

bool _isLongMapsUrl(Uri url) =>
    url.host != 'maps.app.goo.gl' && url.path.startsWith('/maps/');

/// 把分享的短連結展開成完整的地圖網址；任何失敗都回傳 null。
///
/// 只跟著轉址走，不下載頁面；每一步都必須是 `https` 的 Google 網域。
Future<Uri?> resolveMapsUrl(
  Uri url, {
  RedirectFetcher fetch = fetchRedirect,
  Duration timeout = const Duration(seconds: 10),
}) async {
  Future<Uri?> follow() async {
    var current = url;
    for (var i = 0; i <= _maxRedirects; i++) {
      if (!isGoogleMapsHost(current)) return null;
      if (_isLongMapsUrl(current)) return current;
      if (i == _maxRedirects) return null;
      final location = await fetch(current);
      // 手機分享的連結可能停在 `/maps?q=…`；短連結本身沒轉址才算失敗
      if (location == null) {
        return current.host == 'maps.app.goo.gl' ? null : current;
      }
      current = current.resolve(location);
    }
    return null;
  }

  try {
    return await follow().timeout(timeout);
  } catch (_) {
    return null;
  }
}

/// 只讀回應標頭
Future<String?> fetchRedirect(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(url);
    request.followRedirects = false;
    final response = await request.close();
    return response.isRedirect
        ? response.headers.value(HttpHeaders.locationHeader)
        : null;
  } finally {
    client.close(force: true);
  }
}

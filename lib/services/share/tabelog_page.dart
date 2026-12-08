import 'dart:convert';
import 'dart:io';

import 'tabelog_share.dart';

/// 取得頁面的 HTML；失敗回傳 null
typedef PageFetcher = Future<String?> Function(Uri url);

const _maxRedirects = 3;
const _maxBytes = 2 * 1024 * 1024;

/// 下載 Tabelog 店家頁面並取座標；任何失敗都回傳 null。
///
/// 每一步（含轉址）都必須是 `https` 的 Tabelog 網域。
Future<TabelogCoordinates?> fetchTabelogCoordinates(
  Uri url, {
  PageFetcher fetch = fetchTabelogPage,
  Duration timeout = const Duration(seconds: 10),
}) async {
  try {
    final html = await fetch(url).timeout(timeout);
    return html == null ? null : parseTabelogCoordinates(html);
  } catch (_) {
    return null;
  }
}

/// 手動跟轉址，只讀前 [_maxBytes]
Future<String?> fetchTabelogPage(Uri url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    var current = url;
    for (var i = 0; i <= _maxRedirects; i++) {
      if (!isTabelogHost(current)) return null;
      final request = await client.getUrl(current);
      request.followRedirects = false;
      // 預設的 User-Agent 會被擋
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
      );
      final response = await request.close();
      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null) return null;
        current = current.resolve(location);
        continue;
      }
      if (response.statusCode != 200) return null;
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > _maxBytes) break;
      }
      return utf8.decode(bytes, allowMalformed: true);
    }
    return null;
  } finally {
    client.close(force: true);
  }
}

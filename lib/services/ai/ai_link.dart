import 'package:flutter/foundation.dart';

import 'ai_hash.dart';

/// AI 給的連結：`https://nickbanana.github.io/trip#<參數>`（測試版是 `/trip-test`）。
/// 參數放在 `#` 後面，不會傳到伺服器。manifest 與 `docs/app-link/` 也寫了同一個網域。
///
/// 測試版（debug 建置）用另一個路徑，和正式版同時裝也不會搶連結；
/// 路徑要和 `android/app/build.gradle.kts` 的 `appLinkPath` 一致。
const String aiLinkHost = 'nickbanana.github.io';
const String aiReleaseLinkPath = '/trip';
const String aiTestLinkPath = '/trip-test';
const String aiLinkPath = kDebugMode ? aiTestLinkPath : aiReleaseLinkPath;
const String aiLinkBase = 'https://$aiLinkHost$aiLinkPath';

/// 一個連結最多要幾天
const int aiMaxDays = 31;

/// AI 要的一種資料
@immutable
sealed class AiRequest {
  const AiRequest();

  /// 連結裡的寫法（已編碼）；兩個請求相同就是寫法相同
  String get _param;

  @override
  bool operator ==(Object other) =>
      other is AiRequest && other._param == _param;

  @override
  int get hashCode => _param.hashCode;

  @override
  String toString() => _param;
}

/// 旅途總覽
class AiIndex extends AiRequest {
  const AiIndex();
  @override
  String get _param => 'index';
}

/// 一天或連續幾天（含頭尾）
class AiDays extends AiRequest {
  final DateTime from, to;
  const AiDays(this.from, this.to);
  @override
  String get _param =>
      from == to ? 'day=${aiDate(from)}' : 'day=${aiDate(from)}..${aiDate(to)}';
}

/// 行程筆記的一個文字區塊；[note] 是去掉 `.md` 的路徑
class AiSection extends AiRequest {
  final String note, heading;
  const AiSection(this.note, this.heading);
  @override
  String get _param => 'section=${_encode('$note#$heading')}';
}

/// 所有待辦區塊
class AiTodos extends AiRequest {
  const AiTodos();
  @override
  String get _param => 'todos';
}

/// 所有代購區塊
class AiShopping extends AiRequest {
  const AiShopping();
  @override
  String get _param => 'shopping';
}

/// 所有住宿區塊
class AiStays extends AiRequest {
  const AiStays();
  @override
  String get _param => 'stays';
}

/// 景點精簡列表；[list] 為 null 是所有清單
class AiPlaces extends AiRequest {
  final String? list;
  final bool unscheduled;
  const AiPlaces({this.list, this.unscheduled = false});
  @override
  String get _param =>
      'places${list == null ? '' : '=${_encode(list!)}'}'
      '${unscheduled ? '&unscheduled' : ''}';
}

/// 一個景點的完整欄位
class AiPlace extends AiRequest {
  final String list, name;
  const AiPlace(this.list, this.name);
  @override
  String get _param => 'place=${_encode('$list#$name')}';
}

/// 待選行程列表
class AiWishlist extends AiRequest {
  const AiWishlist();
  @override
  String get _param => 'wishlist';
}

/// 一個待選行程的全文；[name] 是去掉 `.md` 的檔名
class AiWish extends AiRequest {
  final String name;
  const AiWish(this.name);
  @override
  String get _param => 'wish=${_encode(name)}';
}

/// 總覽裡的短代號（[aiCodeOf]），要對照現有筆記才知道是哪一項。
/// 中文名稱放進網址會變很長，AI 自己編碼也容易出錯。
class AiCode extends AiRequest {
  final String code;
  final bool unscheduled;
  const AiCode(this.code, {this.unscheduled = false});
  @override
  String get _param => 'k=$code${unscheduled ? '&unscheduled' : ''}';
}

/// 給 AI 的完整規則
class AiGuideRequest extends AiRequest {
  const AiGuideRequest();
  @override
  String get _param => 'guide';
}

/// 解析後的連結；[unknown] 是看不懂的參數原文
typedef AiLink = ({List<AiRequest> requests, List<String> unknown});

/// `2027-02-20`
String aiDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// `encodeComponent` 不編碼括號，但括號會弄斷 Markdown 連結
String _encode(String text) =>
    Uri.encodeComponent(text).replaceAll('(', '%28').replaceAll(')', '%29');

/// [request] 的短代號：連結寫法的雜湊前 6 碼，名稱不變就不變
String aiCodeOf(AiRequest request) => fnv1a(request._param).substring(0, 6);

final RegExp _code = RegExp(r'^[0-9a-f]{6}$');

/// 產生連結。`unscheduled` 對整個連結有效，所以景點請求的設定要一致。
Uri buildAiLink(List<AiRequest> requests) =>
    Uri.parse('$aiLinkBase#${requests.map((r) => r._param).join('&')}');

final RegExp _date = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$');

/// `2027-02-20`；不是合法日期為 null
DateTime? parseAiDate(String text) {
  final m = _date.firstMatch(text);
  if (m == null) return null;
  final month = int.parse(m.group(2)!), day = int.parse(m.group(3)!);
  final date = DateTime(int.parse(m.group(1)!), month, day);
  // DateTime 會把 2/30 進位成 3/2
  return date.month == month && date.day == day ? date : null;
}

AiRequest? _parseDays(String value) {
  final parts = value.split('..');
  if (parts.length > 2) return null;
  final a = parseAiDate(parts.first), b = parseAiDate(parts.last);
  if (a == null || b == null) return null;
  final (from, to) = b.isBefore(a) ? (b, a) : (a, b);
  // 用 UTC 算天數，不受日光節約時間影響
  final days = DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
  return days < aiMaxDays ? AiDays(from, to) : null;
}

/// `筆記#名稱`：以第一個 `#` 切開（區塊標題可能有 `/`，不能用 `/` 分）
AiRequest? _parsePair(
  String value,
  AiRequest Function(String note, String name) make,
) {
  final at = value.indexOf('#');
  if (at <= 0 || at == value.length - 1) return null;
  return make(value.substring(0, at), value.substring(at + 1));
}

AiRequest? _parseParam(String param, {required bool unscheduled}) {
  final at = param.indexOf('=');
  final key = at == -1 ? param : param.substring(0, at);
  final String value;
  try {
    value = at == -1 ? '' : Uri.decodeComponent(param.substring(at + 1)).trim();
  } catch (_) {
    // 百分比編碼壞掉：ArgumentError 或 FormatException
    return null;
  }
  return switch (key) {
    'index' => const AiIndex(),
    'todos' => const AiTodos(),
    'shopping' => const AiShopping(),
    'stays' => const AiStays(),
    'wishlist' => const AiWishlist(),
    'guide' => const AiGuideRequest(),
    'places' => AiPlaces(
      list: value.isEmpty ? null : value,
      unscheduled: unscheduled,
    ),
    'day' => _parseDays(value),
    'section' => _parsePair(value, AiSection.new),
    'place' => _parsePair(value, AiPlace.new),
    'wish' when value.isNotEmpty => AiWish(value),
    'k' when _code.hasMatch(value.toLowerCase()) => AiCode(
      value.toLowerCase(),
      unscheduled: unscheduled,
    ),
    _ => null,
  };
}

/// 聊天文字黏在網址後面的標點
final RegExp aiLinkTail = RegExp(r'[)\].,;。，、；）」]+$');

String _decodeForDisplay(String param) {
  try {
    return Uri.decodeComponent(param);
  } catch (_) {
    return param;
  }
}

/// 分享進來的文字裡的蕉遊連結（Gemini 等不能點連結的 app 可用分享）。
/// 只認 [aiLinkHost] 的連結；沒有就回 null，讓其他分享（地圖、Tabelog）照舊。
AiLink? findAiLinkInText(String text) {
  for (final match in RegExp(r'https?://[^\s<>()\[\]]+').allMatches(text)) {
    final uri = Uri.tryParse(match.group(0)!);
    final link = uri == null ? null : parseAiLink(uri);
    if (link != null) return link;
  }
  return null;
}

/// 解析 AI 給的連結；不是我們的網域與路徑時為 null。
/// 沒有任何看得懂的參數時給總覽。
AiLink? parseAiLink(Uri uri) {
  if (uri.scheme != 'https' ||
      uri.host != aiLinkHost ||
      (uri.path != aiLinkPath && uri.path != '$aiLinkPath/')) {
    return null;
  }
  // Uri 會把沒編碼的中文編碼，標點要用解碼後的樣子比對
  final params = [
    for (final p in uri.fragment.split('&'))
      if (p.trim().isNotEmpty) p.trim(),
  ];
  String withoutTail(String param) {
    final text = _decodeForDisplay(param);
    return text.replaceFirst(aiLinkTail, '');
  }

  bool isFlag(String p) =>
      p == 'unscheduled' || withoutTail(p) == 'unscheduled';
  final unscheduled = params.any(isFlag);

  final requests = <AiRequest>{};
  final unknown = <String>[];
  for (final param in params) {
    if (isFlag(param)) continue;
    final request =
        _parseParam(param, unscheduled: unscheduled) ??
        _parseParam(withoutTail(param), unscheduled: unscheduled);
    if (request != null) {
      requests.add(request);
    } else {
      unknown.add(_decodeForDisplay(param));
    }
  }
  return (
    requests: requests.isEmpty ? const [AiIndex()] : requests.toList(),
    unknown: unknown,
  );
}

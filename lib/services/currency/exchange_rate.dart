import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 抓到的匯率：1 單位的 [from] 等於 [rate] 單位的 [to]
@immutable
class FetchedRate {
  final String from;
  final String to;
  final double rate;

  /// 匯率的日期（服務有給才有）
  final String? date;

  const FetchedRate({
    required this.from,
    required this.to,
    required this.rate,
    this.date,
  });
}

/// 抓匯率失敗（離線、逾時、服務不支援這組幣別…）。[message] 可直接顯示給使用者。
class ExchangeRateException implements Exception {
  final String message;
  const ExchangeRateException(this.message);

  @override
  String toString() => message;
}

typedef ExchangeRateFetcher =
    Future<FetchedRate> Function(String from, String to);

/// 匯率來源：Frankfurter（免金鑰的公開匯率 API）
const String exchangeRateHost = 'api.frankfurter.dev';

/// 設定頁「更新」用的抓取函式；測試時換成假的
final exchangeRateFetcherProvider = Provider<ExchangeRateFetcher>(
  (ref) => fetchExchangeRate,
);

/// 常見的貨幣名稱 → ISO 4217 代碼。schema 的單位是顯示用文字（例如「円」「台幣」），
/// 認不出來時設定頁讓使用者自己填代碼。
const Map<String, String> currencyCodes = {
  '円': 'JPY',
  '日圓': 'JPY',
  '日幣': 'JPY',
  '日元': 'JPY',
  '¥': 'JPY',
  '台幣': 'TWD',
  '新台幣': 'TWD',
  '臺幣': 'TWD',
  'NT\$': 'TWD',
  '美金': 'USD',
  '美元': 'USD',
  '\$': 'USD',
  '歐元': 'EUR',
  '€': 'EUR',
  '韓元': 'KRW',
  '韓幣': 'KRW',
  '₩': 'KRW',
  '人民幣': 'CNY',
  '港幣': 'HKD',
  '泰銖': 'THB',
  '英鎊': 'GBP',
  '£': 'GBP',
  '新幣': 'SGD',
  '星幣': 'SGD',
  '澳幣': 'AUD',
  '加幣': 'CAD',
  '馬幣': 'MYR',
  '越南盾': 'VND',
  '瑞士法郎': 'CHF',
};

/// [unit]（schema 裡的貨幣單位文字）對應的貨幣代碼；已經是三個英文字母就直接用。
/// 認不出來回傳 null。
String? currencyCodeOf(String unit) {
  final u = unit.trim();
  if (RegExp(r'^[A-Za-z]{3}$').hasMatch(u)) return u.toUpperCase();
  return currencyCodes[u];
}

/// 從回應內容取出匯率。支援 `{"rate": 0.2, "date": …}`（v2 單一匯率）
/// 與 `{"rates": {"TWD": 0.2}, "date": …}`（舊格式）。看不懂回傳 null。
FetchedRate? parseExchangeRate(String body, String from, String to) {
  final Object? json;
  try {
    json = jsonDecode(body);
  } on FormatException {
    return null;
  }
  Object? node = json;
  // 有些端點回傳陣列
  if (node is List && node.isNotEmpty) node = node.first;
  if (node is! Map) return null;
  Object? value = node['rate'];
  final rates = node['rates'];
  if (value == null && rates is Map) value = rates[to];
  if (value is! num || !value.isFinite || value <= 0) return null;
  final date = node['date'];
  return FetchedRate(
    from: from,
    to: to,
    rate: value.toDouble(),
    date: date is String ? date : null,
  );
}

/// 向 [exchangeRateHost] 查 1 [from] 等於幾 [to]。失敗丟 [ExchangeRateException]。
Future<FetchedRate> fetchExchangeRate(String from, String to) async {
  final url = Uri.https(exchangeRateHost, '/v2/rate/$from/$to');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(url);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(const Duration(seconds: 15));
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == HttpStatus.notFound ||
        response.statusCode == HttpStatus.unprocessableEntity) {
      throw ExchangeRateException('查不到 $from → $to 的匯率，請確認幣別代碼');
    }
    if (response.statusCode != HttpStatus.ok) {
      throw ExchangeRateException('匯率服務回應異常（${response.statusCode}）');
    }
    final parsed = parseExchangeRate(body, from, to);
    if (parsed == null) {
      throw const ExchangeRateException('看不懂匯率服務的回應');
    }
    return parsed;
  } on ExchangeRateException {
    rethrow;
  } on TimeoutException {
    throw const ExchangeRateException('連線逾時，沿用原本的匯率');
  } on SocketException {
    throw const ExchangeRateException('連不上匯率服務（可能沒有網路），沿用原本的匯率');
  } on HandshakeException {
    throw const ExchangeRateException('連不上匯率服務，沿用原本的匯率');
  } finally {
    client.close(force: true);
  }
}

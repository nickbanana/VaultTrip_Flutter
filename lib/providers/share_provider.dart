import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/share/short_link_resolver.dart';
import 'package:vault_trip/services/share/tabelog_page.dart';

/// 展開短連結用的請求（測試時替換）
final redirectFetcherProvider = Provider<RedirectFetcher>(
  (ref) => fetchRedirect,
);

/// 下載 Tabelog 店家頁面用的請求（測試時替換）
final tabelogPageFetcherProvider = Provider<PageFetcher>(
  (ref) => fetchTabelogPage,
);

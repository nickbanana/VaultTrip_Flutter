import 'package:url_launcher/url_launcher.dart';

/// 筆記裡的連結可以開的協定。筆記可能有貼進來的別人的內容，
/// 其他協定（`intent:`、`file:`、`content:` 等）一律不開。
const Set<String> _allowedSchemes = {
  'http',
  'https',
  'mailto',
  'tel',
  'geo',
  'obsidian',
};

bool isAllowedExternalLink(Uri uri) => _allowedSchemes.contains(uri.scheme);

/// 用外部 app 開啟筆記裡的連結；協定不允許或打不開時回傳 false。
/// 直接試著開，不先問 `canLaunchUrl`：Android 11 起沒在 manifest 宣告的一律回答不行。
Future<bool> openExternalLink(String url) async {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !isAllowedExternalLink(uri)) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

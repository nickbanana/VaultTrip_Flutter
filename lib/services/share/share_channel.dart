import 'package:flutter/services.dart';

/// 與 Android 端（`MainActivity.kt`）收分享文字與連結的 channel
class ShareChannel {
  static const _channel = MethodChannel('vault_trip/share');

  /// 收到分享時呼叫 [onShare]，點了蕉遊的 https 連結時呼叫 [onLink]；
  /// 設定好後立刻各取一次（App 由分享或連結啟動的情況）
  Future<void> listen(
    void Function(String text) onShare, {
    void Function(Uri link)? onLink,
  }) async {
    // 取走即清除，同一個分享或連結不會處理第二次
    Future<String?> take(String method) async {
      try {
        return await _channel.invokeMethod<String>(method);
      } on MissingPluginException {
        // 桌面等沒有原生端的平台
        return null;
      }
    }

    Future<void> takeText() async {
      final text = await take('takeSharedText');
      if (text != null && text.trim().isNotEmpty) onShare(text);
    }

    Future<void> takeLink() async {
      final link = Uri.tryParse(await take('takeLink') ?? '');
      if (link != null && link.hasScheme) onLink?.call(link);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'sharedTextAvailable') await takeText();
      if (call.method == 'linkAvailable') await takeLink();
    });
    await takeText();
    await takeLink();
  }

  /// 存成「下載」資料夾裡的檔案（Android 10 以上）。沒有原生端時丟 [UnsupportedError]。
  static Future<void> saveToDownloads(
    String fileName,
    List<int> bytes, {
    String mimeType = 'text/markdown',
  }) async {
    try {
      await _channel.invokeMethod<void>('saveToDownloads', {
        'name': fileName,
        'bytes': Uint8List.fromList(bytes),
        'mimeType': mimeType,
      });
    } on MissingPluginException {
      throw UnsupportedError('saveToDownloads');
    }
  }
}

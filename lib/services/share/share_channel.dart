import 'package:flutter/services.dart';

/// 與 Android 端（`MainActivity.kt`）收分享文字的 channel
class ShareChannel {
  static const _channel = MethodChannel('vault_trip/share');

  /// 收到分享時呼叫 [onShare]；設定好後立刻取一次（App 由分享啟動的情況）
  Future<void> listen(void Function(String text) onShare) async {
    Future<void> take() async {
      try {
        // 取走即清除，同一個分享不會處理第二次
        final text = await _channel.invokeMethod<String>('takeSharedText');
        if (text != null && text.trim().isNotEmpty) onShare(text);
      } on MissingPluginException {
        // 桌面等沒有原生端的平台
      }
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'sharedTextAvailable') await take();
    });
    await take();
  }
}

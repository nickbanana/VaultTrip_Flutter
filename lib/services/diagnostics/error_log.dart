import 'package:flutter/foundation.dart';

/// 錯誤要記到哪裡；`main()` 設成 `DiagnosticsLog.error`，測試沒設就只有 debugPrint。
/// 用全域的：寫檔的底層與沒有 `ref` 的輔助函式也要能記。
void Function(String message)? errorSink;

/// 動作之前就發現畫面和檔案對不上，沒有例外可記時用
class StaleContentException implements Exception {
  const StaleContentException();

  @override
  String toString() => '畫面上的內容和檔案對不上';
}

/// 堆疊只留最上面幾層，夠看出是哪個動作
const int _stackLines = 12;

/// 記下一個錯誤，不管「Log」有沒有開（見 `DiagnosticsLog.error`）。
///
/// 給使用者看的提示幾秒就消失，所以每個顯示錯誤的地方都要呼叫。[what] 是正在做的事；
/// [stack] 不給就用呼叫當下的，看得出是從哪個動作來的。
void recordError(Object error, {String? what, StackTrace? stack}) {
  final frames = '${stack ?? StackTrace.current}'
      .split('\n')
      .where((l) => l.trim().isNotEmpty && !l.contains('recordError'))
      .take(_stackLines)
      .map((l) => '    $l')
      .join('\n');
  final message =
      '${what == null ? '' : '$what：'}${error.runtimeType}：$error\n$frames';
  debugPrint(message);
  errorSink?.call(message);
}

/// 沒有被接住的錯誤（Flutter 框架與非同步程式）也記下來，原本的處理照舊
void recordUncaughtErrors() {
  final onFlutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    onFlutterError?.call(details);
    recordError(details.exception, what: '未處理的錯誤', stack: details.stack);
  };
  final dispatcher = PlatformDispatcher.instance;
  final onError = dispatcher.onError;
  dispatcher.onError = (error, stack) {
    recordError(error, what: '未處理的錯誤', stack: stack);
    return onError?.call(error, stack) ?? false;
  };
}

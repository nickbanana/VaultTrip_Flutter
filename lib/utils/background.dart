import 'package:flutter/foundation.dart';

/// 測試設成 true 時 [runInBackground] 直接在原本的 isolate 執行。
/// testWidgets 的假時鐘等不到真的 isolate，只能睡真實時間。
@visibleForTesting
bool debugRunBackgroundInline = false;

/// 在背景 isolate 執行 [callback]（同 [compute]）
Future<R> runInBackground<M, R>(
  ComputeCallback<M, R> callback,
  M message,
) async {
  if (debugRunBackgroundInline) return callback(message);
  return compute(callback, message);
}

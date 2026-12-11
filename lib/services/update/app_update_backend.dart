/// Google Play 上的更新狀態
enum PlayUpdateStatus {
  /// 已是最新版，或這個安裝不是從 Play 來的
  none,

  /// Play 上有新版可下載
  available,

  /// 新版已下載完，等重新啟動安裝
  downloaded,
}

/// 開始下載更新的結果
enum StartUpdateResult { started, declined, failed }

/// Google Play 的 App 內更新。Android 用 `in_app_update` 實作；
/// 其他平台與測試預設不做事，測試可以 override。
abstract class AppUpdateBackend {
  /// 是否有這個平台的更新功能
  bool get supported;

  /// 問 Play 現在的更新狀態。不是從 Play 安裝的版本（如 debug、側載）會丟例外
  Future<PlayUpdateStatus> check();

  /// 開始彈性更新（Play 會跳確認對話框，同意後在背景下載）。
  /// 下載完成時回傳 [StartUpdateResult.started]
  Future<StartUpdateResult> startFlexible();

  /// 安裝已下載的更新，app 會重新啟動
  Future<void> complete();
}

/// 不支援的平台（以及測試預設值）：什麼都不做
class NoopAppUpdateBackend implements AppUpdateBackend {
  const NoopAppUpdateBackend();

  @override
  bool get supported => false;
  @override
  Future<PlayUpdateStatus> check() async => PlayUpdateStatus.none;
  @override
  Future<StartUpdateResult> startFlexible() async => StartUpdateResult.failed;
  @override
  Future<void> complete() async {}
}

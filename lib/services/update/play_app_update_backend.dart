import 'package:in_app_update/in_app_update.dart';
import 'package:vault_trip/services/update/app_update_backend.dart';

/// 用 Google Play 的 In-App Updates API。只有從 Play 安裝的版本才查得到更新。
class PlayAppUpdateBackend implements AppUpdateBackend {
  @override
  bool get supported => true;

  @override
  Future<PlayUpdateStatus> check() async {
    final info = await InAppUpdate.checkForUpdate();
    if (info.installStatus == InstallStatus.downloaded) {
      return PlayUpdateStatus.downloaded;
    }
    if (info.updateAvailability == UpdateAvailability.updateAvailable &&
        info.flexibleUpdateAllowed) {
      return PlayUpdateStatus.available;
    }
    return PlayUpdateStatus.none;
  }

  @override
  Future<StartUpdateResult> startFlexible() async {
    final result = await InAppUpdate.startFlexibleUpdate();
    return switch (result) {
      AppUpdateResult.success => StartUpdateResult.started,
      AppUpdateResult.userDeniedUpdate => StartUpdateResult.declined,
      AppUpdateResult.inAppUpdateFailed => StartUpdateResult.failed,
    };
  }

  @override
  Future<void> complete() => InAppUpdate.completeFlexibleUpdate();
}

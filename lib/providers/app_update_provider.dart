import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/update/app_update_backend.dart';
import 'package:vault_trip/services/update/play_app_update_backend.dart';

/// Google Play 的 App 內更新。只有 Android 有實作；其他平台與測試預設不做事，測試可以 override。
/// 用真正的作業系統判斷，不看 `defaultTargetPlatform`（widget 測試裡它預設是 Android）。
final appUpdateBackendProvider = Provider<AppUpdateBackend>(
  (ref) => !kIsWeb && Platform.isAndroid
      ? PlayAppUpdateBackend()
      : const NoopAppUpdateBackend(),
);

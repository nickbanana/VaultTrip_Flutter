import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:vault_trip/services/storage/saf_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/states/settings_state.dart';

class SettingsNotifier extends AsyncNotifier<SettingsState> {
  static const String _vaultPathKey = 'vault_path';
  @override
  Future<SettingsState> build() async {
    final prefs = SharedPreferencesAsync();
    final savedVaultPath = await prefs.getString(_vaultPathKey);
    return SettingsState(vaultPath: savedVaultPath, isLoading: false);
  }

  /// 選擇並儲存旅途資料夾。回傳 true 表示選了新的資料夾；
  /// 取消選擇時維持原本的設定並回傳 false。
  Future<bool> selectAndSaveVaultPath() async {
    final path = await pickFolder();
    if (path == null || path.isEmpty) return false;
    final previous = state.value?.vaultPath;
    if (previous != null && previous != path && isSafLocation(previous)) {
      await const SafPlatform().release(previous);
    }
    final prefs = SharedPreferencesAsync();
    await prefs.setString(_vaultPathKey, path);
    state = AsyncValue.data(state.value!.copyWith(vaultPath: path));
    return true;
  }

  /// Android 用 SAF（回傳 tree URI，授權會持久化）；其他平台（桌面開發）用一般路徑。
  /// 取消時回傳 null。
  Future<String?> pickFolder() async {
    if (Platform.isAndroid) return const SafPlatform().pickDirectory();
    // pickDirectory() 回傳 Uri；這裡只在桌面開發使用，需要的是一般路徑。
    // ignore: deprecated_member_use
    return FilePicker.getDirectoryPath(
      dialogTitle: '選擇資料夾',
      windowsOptions: const WindowsOptions(lockParentWindow: true),
      linuxOptions: const LinuxOptions(lockParentWindow: true),
    );
  }

  Future<void> clearVaultPath() async {
    final previous = state.value?.vaultPath;
    state = AsyncValue.data(state.value!.copyWith(isLoading: true));
    if (previous != null && isSafLocation(previous)) {
      await const SafPlatform().release(previous);
    }
    final prefs = SharedPreferencesAsync();
    await prefs.remove(_vaultPathKey);
    state = AsyncValue.data(SettingsState(isLoading: false));
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, SettingsState>(
  SettingsNotifier.new,
);

/// 旅途資料夾的存取狀態
enum VaultAccess {
  /// 尚未選擇資料夾
  none,

  /// 可以存取
  ok,

  /// SAF 授權失效（被撤銷、或資料夾被刪除／移走），需要重新選擇
  lost,

  /// Android 上舊版留下的檔案路徑：沒有「所有檔案存取」權限就讀不到，需要重新選擇
  legacyPath,
}

final vaultAccessProvider = FutureProvider<VaultAccess>((ref) async {
  final settings = await ref.watch(settingsProvider.future);
  final location = settings.vaultPath;
  if (location == null || location.isEmpty) return VaultAccess.none;
  if (isSafLocation(location)) {
    return await const SafPlatform().hasAccess(location)
        ? VaultAccess.ok
        : VaultAccess.lost;
  }
  return Platform.isAndroid ? VaultAccess.legacyPath : VaultAccess.ok;
});

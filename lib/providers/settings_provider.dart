import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:vault_trip/states/settings_state.dart';

class SettingsNotifier extends AsyncNotifier<SettingsState> {
  static const String _vaultPathKey = 'vault_path';
  @override
  Future<SettingsState> build() async {
    final prefs = SharedPreferencesAsync();
    final savedVaultPath = await prefs.getString(_vaultPathKey);
    return SettingsState(vaultPath: savedVaultPath, isLoading: false);
  }
  
  Future<void> selectAndSaveVaultPath() async {
    final path = await pickFolder();
    final prefs = SharedPreferencesAsync();
    await prefs.setString(_vaultPathKey, path);
    state = AsyncValue.data(state.value!.copyWith(vaultPath: path));
  }

  Future<String> pickFolder() async {
    String? selectedDirectory = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '選擇資料夾',
      lockParentWindow: true,
    );

    if (selectedDirectory != null) {
      return selectedDirectory;
    }

    return '';
  }

  Future<void> clearVaultPath() async {
    state = AsyncValue.data(state.value!.copyWith(isLoading: true));
    final prefs = SharedPreferencesAsync();
    await prefs.remove(_vaultPathKey);
    state = AsyncValue.data(SettingsState(isLoading: false));
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);

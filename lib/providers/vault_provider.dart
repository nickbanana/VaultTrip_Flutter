import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/storage/vault_storage.dart';
import 'settings_provider.dart';
import 'vault_storage_provider.dart';

@immutable
class VaultState {
  final bool isLoading;

  /// 瀏覽過的資料夾（相對於旅途資料夾；根目錄是空字串）
  final List<String> navigationStack;
  final List<VaultEntry> currentFiles;
  String? get currentPath =>
      navigationStack.isNotEmpty ? navigationStack.last : null;
  bool get canNavigateBack => navigationStack.length > 1;
  const VaultState({
    required this.isLoading,
    required this.navigationStack,
    required this.currentFiles,
  });

  factory VaultState.initial() {
    return const VaultState(
      isLoading: false,
      navigationStack: [],
      currentFiles: [],
    );
  }

  VaultState copyWith({
    bool? isLoading,
    List<String>? navigationStack,
    List<VaultEntry>? currentFiles,
  }) {
    return VaultState(
      isLoading: isLoading ?? this.isLoading,
      navigationStack: navigationStack ?? this.navigationStack,
      currentFiles: currentFiles ?? this.currentFiles,
    );
  }
}

class VaultNotifier extends Notifier<VaultState> {
  @override
  VaultState build() {
    final settings = ref.watch(settingsProvider);
    return settings.when(
      data: (settings) {
        final vaultPath = settings.vaultPath;
        if (vaultPath != null && vaultPath.isNotEmpty) {
          // 換了資料夾（儲存實作）就要重新列出
          ref.watch(vaultStorageProvider);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _updateFileList();
          });
          return VaultState.initial().copyWith(navigationStack: ['']);
        }
        return VaultState.initial();
      },
      loading: () => VaultState.initial().copyWith(isLoading: true),
      error: (e, s) => VaultState.initial().copyWith(isLoading: false),
    );
  }

  Future<void> navigateToDirectory(String directoryPath) async {
    final storage = await ref.read(vaultStorageProvider.future);
    if (await storage.isDirectory(directoryPath)) {
      final newStack = List<String>.from(state.navigationStack)
        ..add(directoryPath);
      state = state.copyWith(navigationStack: newStack);
      await _updateFileList();
    }
  }

  Future<void> navigateBack() async {
    if (state.canNavigateBack) {
      final newStack = List<String>.from(state.navigationStack)..removeLast();
      state = state.copyWith(navigationStack: newStack);
      await _updateFileList();
    }
  }

  Future<void> _updateFileList() async {
    if (state.currentPath == null) return;

    state = state.copyWith(isLoading: true);
    List<VaultEntry> files = [];
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final entries = await storage.list(state.currentPath!);
      files =
          entries
              .where((entry) => !entry.isHidden)
              .where((entry) => entry.isDirectory || entry.name.endsWith('.md'))
              .toList()
            ..sort((a, b) {
              if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
    } catch (e) {
      debugPrint('Error updating file list: $e');
      // 可以考慮在這裡設定一個錯誤狀態
    }
    state = state.copyWith(isLoading: false, currentFiles: files);
  }
}

final vaultProvider = NotifierProvider<VaultNotifier, VaultState>(
  VaultNotifier.new,
);

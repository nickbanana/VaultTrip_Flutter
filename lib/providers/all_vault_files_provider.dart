import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'vault_storage_provider.dart';

/// 遞迴掃描旅途資料夾，回傳所有檔案的路徑（相對於資料夾根目錄、以 `/` 分隔、已排序）。
/// 隱藏檔與隱藏資料夾（例如 Syncthing 的 `.stversions`）底下的內容不會列入。
final allVaultFilesProvider = FutureProvider<List<String>>((ref) async {
  final storage = await ref.watch(vaultStorageProvider.future);
  final entries = await storage.listFilesRecursive();
  final paths = [
    for (final entry in entries)
      if (!entry.path.split('/').any((part) => part.startsWith('.'))) entry.path,
  ]..sort();
  return paths;
});

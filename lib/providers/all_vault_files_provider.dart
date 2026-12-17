import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'vault_storage_provider.dart';

/// 遞迴掃描旅途資料夾，回傳所有檔案（已依路徑排序，附修改時間與大小）。
/// 隱藏檔與隱藏資料夾（例如 Syncthing 的 `.stversions`）底下的內容不會列入。
final allVaultEntriesProvider = FutureProvider<List<VaultEntry>>((ref) async {
  final storage = await ref.watch(vaultStorageProvider.future);
  final entries = await storage.listFilesRecursive('', false);
  return [...entries]..sort((a, b) => a.path.compareTo(b.path));
});

/// 所有檔案的路徑（相對於資料夾根目錄、以 `/` 分隔、已排序）。
final allVaultFilesProvider = FutureProvider<List<String>>((ref) async {
  final entries = await ref.watch(allVaultEntriesProvider.future);
  return [for (final entry in entries) entry.path];
});

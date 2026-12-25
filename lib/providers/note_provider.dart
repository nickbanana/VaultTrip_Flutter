import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';

/// 筆記的原始內容；參數是相對於旅途資料夾的路徑
final noteContentProvider = FutureProvider.family<String, String>((
  ref,
  filePath,
) async {
  final storage = await ref.watch(vaultStorageProvider.future);
  // 讀不到時向上拋出錯誤，讓 UI 層的 .when() 可以捕捉到
  return storage.readString(filePath);
}, retry: (_, _) => null); // 讀不到檔案時直接顯示錯誤，由使用者下拉重試

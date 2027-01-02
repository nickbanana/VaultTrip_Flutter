import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 超過這個大小的圖片不載入：整份要放進記憶體，太大 App 會被系統關掉。
/// App 自己存的只有幾百 KB，這是防從電腦放進來的原始檔。
const int maxVaultImageBytes = 30 * 1024 * 1024;

/// 旅途資料夾裡某張圖片的內容（路徑相對於資料夾）。
/// 只看這個檔案的修改時間與大小：別的檔案變動不重讀，這張換了（例如同步）才重讀。
final vaultImageProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, path) async {
    final (_, size) = await ref.watch(
      allVaultEntriesProvider.selectAsync((entries) {
        final entry = entries.where((e) => e.path == path).firstOrNull;
        return (entry?.modifiedMs, entry?.size);
      }),
    );
    if (size != null && size > maxVaultImageBytes) {
      throw VaultStorageException(path, '圖片太大：$size');
    }
    final storage = await ref.watch(vaultStorageProvider.future);
    return storage.readBytes(path);
  },
  // 讀不到就顯示破圖，下拉重整再試
  retry: (_, _) => null,
);

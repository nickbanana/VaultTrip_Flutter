import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/storage/guarded_saf_storage.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/saf_vault_storage.dart';
import 'package:vault_trip/services/storage/save_journal.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 存檔副本放在 App 的私有空間，換旅途資料夾也共用同一個
final _saveJournalProvider = Provider<SaveJournal>(
  (ref) => SaveJournal(
    () async => Directory(
      p.join((await getApplicationSupportDirectory()).path, 'save_journal'),
    ),
  ),
);

/// 目前旅途資料夾的檔案存取。
/// 整個 app 只有這裡決定「用哪一種儲存實作」；其他地方只認得 [VaultStorage]。
///
/// 等設定載入完才會給出結果，下游不會拿到「設定還沒載入」時的空資料夾。
final vaultStorageProvider = FutureProvider<VaultStorage>((ref) async {
  final settings = await ref.watch(settingsProvider.future);
  final vaultPath = settings.vaultPath;
  if (vaultPath == null || vaultPath.isEmpty) return const NoVaultStorage();
  if (isSafLocation(vaultPath)) {
    return GuardedSafStorage(
      SafVaultStorage(vaultPath),
      ref.watch(_saveJournalProvider),
    );
  }
  return IoVaultStorage(vaultPath);
});

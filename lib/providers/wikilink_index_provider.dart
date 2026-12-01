import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

/// 以「相對於旅途資料夾的路徑」操作的 [WikiLinkIndex]
class VaultLinkIndex {
  final WikiLinkIndex _index;

  VaultLinkIndex._(this._index);

  factory VaultLinkIndex({required Iterable<String> filePaths}) {
    // Obsidian 不索引隱藏檔與隱藏資料夾（例如 Syncthing 的 .stversions）
    final visible = filePaths.where(
      (path) => !path.split('/').any((part) => part.startsWith('.')),
    );
    return VaultLinkIndex._(WikiLinkIndex(visible));
  }

  /// 回傳目標檔案的路徑（相對於旅途資料夾），找不到時回傳 null。
  /// [sourcePath] 是連結所在筆記的路徑（同樣是相對路徑）。
  String? resolve(String linkpath, {String? sourcePath}) =>
      _index.resolve(linkpath, sourcePath: sourcePath ?? '');
}

/// 只依檔案清單建立，不讀取檔案內容
final wikiLinkIndexProvider = FutureProvider<VaultLinkIndex>((ref) async {
  final files = await ref.watch(allVaultFilesProvider.future);
  return VaultLinkIndex(filePaths: files);
});

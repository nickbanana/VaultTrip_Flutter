import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

/// 以絕對路徑操作的 [WikiLinkIndex]
class VaultLinkIndex {
  final String vaultPath;
  final Map<String, String> _absoluteByRelative;
  final WikiLinkIndex _index;

  VaultLinkIndex._(this.vaultPath, this._absoluteByRelative)
    : _index = WikiLinkIndex(_absoluteByRelative.keys);

  factory VaultLinkIndex({
    required String vaultPath,
    required Iterable<String> filePaths,
  }) {
    final absoluteByRelative = <String, String>{};
    for (final path in filePaths) {
      final relative = _toRelative(vaultPath, path);
      // Obsidian 不索引隱藏檔與隱藏資料夾（例如 Syncthing 的 .stversions）
      if (relative.split('/').any((part) => part.startsWith('.'))) continue;
      absoluteByRelative[relative] = path;
    }
    return VaultLinkIndex._(vaultPath, absoluteByRelative);
  }

  /// 回傳目標檔案的絕對路徑，找不到時回傳 null。[sourcePath] 為絕對路徑。
  String? resolve(String linkpath, {String? sourcePath}) {
    final relative = _index.resolve(
      linkpath,
      sourcePath: sourcePath == null ? '' : _toRelative(vaultPath, sourcePath),
    );
    return _absoluteByRelative[relative];
  }

  static String _toRelative(String vaultPath, String path) =>
      p.split(p.relative(path, from: vaultPath)).join('/');
}

/// 只依檔案清單建立，不讀取檔案內容
final wikiLinkIndexProvider = FutureProvider<VaultLinkIndex>((ref) async {
  final files = await ref.watch(allVaultFilesProvider.future);
  final settings = await ref.watch(settingsProvider.future);
  return VaultLinkIndex(
    vaultPath: settings.vaultPath ?? '',
    filePaths: files.map((file) => file.path),
  );
});

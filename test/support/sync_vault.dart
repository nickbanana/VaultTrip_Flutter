import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 測試用的 [IoVaultStorage]：檔案仍是真的（暫存資料夾），但全部用同步 API。
///
/// testWidgets 在假時鐘裡跑，非同步的 dart:io 不會隨 pump 完成，只能用真實時間
/// 睡一會兒再碰運氣，又慢、機器忙的時候又會失敗。同步讀寫只剩 microtask，
/// pump 一定跑得完。IoVaultStorage 本身由 test/storage/io_vault_storage_test.dart 驗證。
class SyncVaultStorage extends IoVaultStorage {
  const SyncVaultStorage(super.rootPath);

  String _abs(String path) {
    final normalized = normalizeVaultPath(path);
    return normalized.isEmpty
        ? rootPath
        : p.joinAll([rootPath, ...normalized.split('/')]);
  }

  String _rel(String absolute) =>
      p.split(p.relative(absolute, from: rootPath)).join('/');

  T _guard<T>(String path, T Function() body) {
    try {
      return body();
    } on FileSystemException catch (e) {
      throw VaultStorageException(
        path,
        e.message,
        kind: e is PathNotFoundException
            ? VaultStorageErrorKind.notFound
            : VaultStorageErrorKind.io,
      );
    }
  }

  @override
  Future<bool> exists(String path) async =>
      FileSystemEntity.typeSync(_abs(path)) != FileSystemEntityType.notFound;

  @override
  Future<bool> isDirectory(String path) async =>
      Directory(_abs(path)).existsSync();

  @override
  Future<List<VaultEntry>> list(String directory) async {
    final dir = Directory(_abs(directory));
    if (!dir.existsSync()) return const [];
    return _guard(directory, () {
      return [
        for (final e in dir.listSync(followLinks: false))
          if (e is File || e is Directory)
            VaultEntry(path: _rel(e.path), isDirectory: e is Directory),
      ];
    });
  }

  @override
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]) async {
    final dir = Directory(_abs(directory));
    if (!dir.existsSync()) return const [];
    return _guard(directory, () {
      final entries = <VaultEntry>[];
      for (final f in dir.listSync(recursive: true, followLinks: false)) {
        if (f is! File) continue;
        final path = _rel(f.path);
        if (!includeHidden && path.split('/').any((s) => s.startsWith('.'))) {
          continue;
        }
        final stat = f.statSync();
        entries.add(
          VaultEntry(
            path: path,
            isDirectory: false,
            modifiedMs: stat.modified.millisecondsSinceEpoch,
            size: stat.size,
          ),
        );
      }
      return entries;
    });
  }

  @override
  Future<String> readString(String path) async =>
      _guard(path, () => File(_abs(path)).readAsStringSync());

  @override
  Future<Uint8List> readBytes(String path) async =>
      _guard(path, () => File(_abs(path)).readAsBytesSync());

  @override
  Future<bool> createIfMissing(String path, String content) =>
      createBytesIfMissing(path, utf8.encode(content));

  @override
  Future<bool> createBytesIfMissing(String path, Uint8List bytes) async {
    final file = File(_abs(path));
    if (file.existsSync()) return false;
    _guard(path, () {
      file.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
    });
    return true;
  }

  @override
  Future<void> writeString(String path, String content) async =>
      _guard(path, () {
        final file = File(_abs(path));
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(content);
      });

  @override
  Future<VaultFileStat?> stat(String path) async {
    final file = File(_abs(path));
    if (!file.existsSync()) return null;
    final stat = file.statSync();
    return VaultFileStat(modified: stat.modified, size: stat.size);
  }
}

/// 放進 ProviderScope 的 overrides：依 settingsProvider 的資料夾給 [SyncVaultStorage]
final syncVaultOverride = vaultStorageProvider.overrideWith((ref) async {
  final path = (await ref.watch(settingsProvider.future)).vaultPath;
  if (path == null || path.isEmpty) return const NoVaultStorage();
  return SyncVaultStorage(path);
});

/// 讓載入、寫檔與轉場跑完。只推進假時鐘，不花真實時間。
Future<void> settle(WidgetTester tester, [int times = 6]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// 推進到 [finder] 出現，再把轉場跑完
Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

/// 推進到 [file] 存在且內容符合 [done]
Future<void> waitForFile(
  WidgetTester tester,
  File file,
  bool Function(String content) done,
) async {
  for (
    var i = 0;
    i < 300 && !(file.existsSync() && done(file.readAsStringSync()));
    i++
  ) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

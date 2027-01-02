import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'vault_storage.dart';

/// 以一般檔案系統（`dart:io`）實作的 [VaultStorage]。
/// [rootPath] 是旅途資料夾的絕對路徑，只有這一個類別知道它。
class IoVaultStorage implements VaultStorage {
  final String rootPath;

  const IoVaultStorage(this.rootPath);

  String _absolute(String path) {
    final normalized = normalizeVaultPath(path);
    if (normalized.isEmpty) return rootPath;
    return p.joinAll([rootPath, ...normalized.split('/')]);
  }

  /// 絕對路徑轉回相對路徑（以 `/` 分隔）
  String _relative(String absolute) =>
      p.split(p.relative(absolute, from: rootPath)).join('/');

  VaultStorageException _wrap(String path, FileSystemException e) =>
      VaultStorageException(
        path,
        e.message,
        kind: e is PathNotFoundException
            ? VaultStorageErrorKind.notFound
            : VaultStorageErrorKind.io,
      );

  @override
  Future<bool> exists(String path) async {
    final absolute = _absolute(path);
    return await File(absolute).exists() || await Directory(absolute).exists();
  }

  @override
  Future<bool> isDirectory(String path) => Directory(_absolute(path)).exists();

  @override
  Future<List<VaultEntry>> list(String directory) async {
    final dir = Directory(_absolute(directory));
    if (!await dir.exists()) return const [];
    try {
      final entries = <VaultEntry>[];
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File && entity is! Directory) continue;
        entries.add(
          VaultEntry(
            path: _relative(entity.path),
            isDirectory: entity is Directory,
          ),
        );
      }
      return entries;
    } on FileSystemException catch (e) {
      throw _wrap(directory, e);
    }
  }

  @override
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]) async {
    final dir = Directory(_absolute(directory));
    if (!await dir.exists()) return const [];
    try {
      final entries = <VaultEntry>[];
      await for (final entity in dir.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File) {
          final relative = _relative(entity.path);
          if (!includeHidden &&
              relative.split('/').any((part) => part.startsWith('.'))) {
            continue;
          }
          final stat = await entity.stat();
          entries.add(
            VaultEntry(
              path: relative,
              isDirectory: false,
              modifiedMs: stat.modified.millisecondsSinceEpoch,
              size: stat.size,
            ),
          );
        }
      }
      return entries;
    } on FileSystemException catch (e) {
      throw _wrap(directory, e);
    }
  }

  @override
  Future<String> readString(String path) async {
    try {
      return await File(_absolute(path)).readAsString();
    } on FileSystemException catch (e) {
      throw _wrap(path, e);
    }
  }

  @override
  Future<Uint8List> readBytes(String path) async {
    try {
      return await File(_absolute(path)).readAsBytes();
    } on FileSystemException catch (e) {
      throw _wrap(path, e);
    }
  }

  @override
  Future<bool> createIfMissing(String path, String content) =>
      createBytesIfMissing(path, utf8.encode(content));

  @override
  Future<bool> createBytesIfMissing(String path, Uint8List bytes) async {
    final file = File(_absolute(path));
    try {
      await file.create(recursive: true, exclusive: true);
    } on PathExistsException {
      return false;
    } on FileSystemException catch (e) {
      throw _wrap(path, e);
    }
    try {
      await file.writeAsBytes(bytes, flush: true);
    } on FileSystemException catch (e) {
      // 寫到一半失敗：不要留下空檔案，免得之後被當成「已存在」
      try {
        await file.delete();
      } on FileSystemException {
        // 清不掉就算了，原本的錯誤比較重要
      }
      throw _wrap(path, e);
    }
    return true;
  }

  @override
  Future<void> writeString(String path, String content) async {
    final target = File(_absolute(path));
    final temp = File(
      p.join(
        target.parent.path,
        '.${p.basename(target.path)}.vaulttrip-tmp-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    try {
      await target.parent.create(recursive: true);
      await temp.writeAsString(content, flush: true);
      await temp.rename(target.path);
    } on FileSystemException catch (e) {
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {
        // 清不掉就算了
      }
      throw _wrap(path, e);
    }
  }

  @override
  Future<VaultFileStat?> stat(String path) async {
    final file = File(_absolute(path));
    if (!await file.exists()) return null;
    try {
      final stat = await file.stat();
      return VaultFileStat(modified: stat.modified, size: stat.size);
    } on FileSystemException catch (e) {
      throw _wrap(path, e);
    }
  }
}

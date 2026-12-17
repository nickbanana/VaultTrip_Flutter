import 'dart:convert';

import 'package:flutter/services.dart';

import 'vault_storage.dart';

/// 與 Android 端（`MainActivity.kt`）溝通的 channel 名稱
const safChannelName = 'vault_trip/saf';

/// Android SAF（Storage Access Framework）：使用者選一個資料夾（tree URI），
/// App 只能存取那個資料夾，不需要「所有檔案存取」權限。
class SafPlatform {
  final MethodChannel _channel;

  const SafPlatform([this._channel = const MethodChannel(safChannelName)]);

  /// 讓使用者選資料夾並持久化授權。取消時回傳 null。
  Future<String?> pickDirectory() =>
      _channel.invokeMethod<String>('pickDirectory');

  /// 授權是否仍然有效（沒被撤銷、資料夾也還在）
  Future<bool> hasAccess(String tree) async =>
      await _channel.invokeMethod<bool>('hasAccess', {'tree': tree}) ?? false;

  /// 放掉持久化授權
  Future<void> release(String tree) =>
      _channel.invokeMethod<void>('release', {'tree': tree});
}

/// 以 SAF 實作的 [VaultStorage]。[treeUri] 是 `content://…/tree/…` 開頭的字串。
class SafVaultStorage implements VaultStorage {
  final String treeUri;
  final MethodChannel _channel;

  SafVaultStorage(this.treeUri, [MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(safChannelName);

  Future<T?> _call<T>(
    String method,
    String path, [
    Map<String, Object?>? extra,
  ]) async {
    try {
      return await _channel.invokeMethod<T>(method, {
        'tree': treeUri,
        'path': path,
        ...?extra,
      });
    } on PlatformException catch (e) {
      throw VaultStorageException(
        path,
        e.message ?? e.code,
        kind: e.code == 'notFound'
            ? VaultStorageErrorKind.notFound
            : VaultStorageErrorKind.io,
        cause: e,
      );
    }
  }

  List<VaultEntry> _entries(List<Object?>? raw) => [
    for (final item in raw ?? const [])
      VaultEntry(
        path: (item as Map)['path'] as String,
        isDirectory: item['isDir'] as bool,
        modifiedMs: (item['modified'] as num?)?.toInt(),
        size: (item['size'] as num?)?.toInt(),
      ),
  ];

  @override
  Future<bool> exists(String path) async =>
      await _call<Map<Object?, Object?>>('stat', normalizeVaultPath(path)) !=
      null;

  @override
  Future<bool> isDirectory(String path) async {
    final stat = await _call<Map<Object?, Object?>>(
      'stat',
      normalizeVaultPath(path),
    );
    return stat?['isDir'] == true;
  }

  @override
  Future<List<VaultEntry>> list(String directory) async => _entries(
    await _call<List<Object?>>('list', normalizeVaultPath(directory)),
  );

  @override
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]) async => _entries(
    await _call<List<Object?>>(
      'listFilesRecursive',
      normalizeVaultPath(directory),
      {'includeHidden': includeHidden},
    ),
  );

  @override
  Future<String> readString(String path) async {
    final bytes = await _call<Uint8List>('read', normalizeVaultPath(path));
    try {
      return utf8.decode(bytes ?? Uint8List(0));
    } on FormatException catch (e) {
      throw VaultStorageException(
        path,
        '不是有效的 UTF-8 文字檔：${e.message}',
        cause: e,
      );
    }
  }

  @override
  Future<String?> readStringIfExists(String path) async {
    try {
      return await readString(path);
    } on VaultStorageException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }

  @override
  Future<bool> createIfMissing(String path, String content) async =>
      await _call<bool>('write', normalizeVaultPath(path), {
        'bytes': Uint8List.fromList(utf8.encode(content)),
        'createOnly': true,
      }) ??
      false;

  /// SAF 沒有原子取代：已存在的檔案是直接截斷後寫入，
  /// 寫入途中被同步工具讀到時可能看到不完整的內容。
  @override
  Future<void> writeString(String path, String content) async {
    await _call<bool>('write', normalizeVaultPath(path), {
      'bytes': Uint8List.fromList(utf8.encode(content)),
      'createOnly': false,
    });
  }

  @override
  Future<VaultFileStat?> stat(String path) async {
    final stat = await _call<Map<Object?, Object?>>(
      'stat',
      normalizeVaultPath(path),
    );
    if (stat == null || stat['isDir'] == true) return null;
    final modified = stat['modified'] as int?;
    return VaultFileStat(
      modified: DateTime.fromMillisecondsSinceEpoch(modified ?? 0),
      size: (stat['size'] as int?) ?? 0,
    );
  }
}

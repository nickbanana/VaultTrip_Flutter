import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'migration_backup.dart';
import 'saf_vault_storage.dart';
import 'save_journal.dart';
import 'vault_storage.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';

/// [SafVaultStorage] 加上「存檔中斷」的保護。
///
/// SAF 只能先清空檔案再寫入，途中 App 被關掉、沒電或空間不足，筆記會變成空的或只剩前半。
/// 所以存檔前先在 [SaveJournal] 留一份新內容；下次讀寫旅途資料夾之前，還有副本就比對：
///
/// - 檔案和副本相同：其實存完了，刪掉副本。
/// - 檔案是空的，或是副本的前半：沒寫完，用副本補完。
/// - 其他（例如在 Obsidian 改過、檔案被刪除）：不動檔案，副本移到 `.vault_trip/backups/`。
class GuardedSafStorage implements VaultStorage {
  final SafVaultStorage _inner;
  final SaveJournal _journal;

  /// 沒有等著處理的副本。啟動時與存檔失敗後是 false。
  bool _settled = false;

  GuardedSafStorage(this._inner, this._journal);

  Future<void> _settle() async {
    if (_settled) return;
    await _journal.synchronized(() async {
      if (_settled) return;
      try {
        for (final save in await _journal.pending(_inner.treeUri)) {
          await _resolve(save);
        }
        _settled = true;
      } catch (e) {
        // 不擋住讀取；副本還在，下次讀寫再試
        recordError(e, what: '處理未完成的存檔失敗');
      }
    });
  }

  Future<void> _resolve(PendingSave save) async {
    final expected = utf8.encode(save.content);
    final Uint8List? current;
    try {
      current = await _inner.readBytes(save.path);
    } on VaultStorageException catch (e) {
      if (!e.isNotFound) rethrow;
      await _keepCopy(save);
      return;
    }
    if (!_isPrefix(current, expected)) {
      await _keepCopy(save);
      return;
    }
    if (current.length < expected.length) {
      await _inner.writeString(save.path, save.content);
      debugPrint('上次存檔沒有完成，已補完：${save.path}');
    }
    await save.discard();
  }

  Future<void> _keepCopy(PendingSave save) async {
    final folder = '$backupRoot/${backupStamp(save.startedAt)}-unfinished';
    for (var attempt = 1; ; attempt++) {
      final target =
          '${attempt == 1 ? folder : '$folder-$attempt'}/${save.path}';
      if (await _inner.createIfMissing(target, save.content)) {
        debugPrint('上次存檔沒有完成，但檔案已有其他改動，未存的內容放在：$target');
        break;
      }
    }
    await save.discard();
  }

  static bool _isPrefix(Uint8List part, Uint8List whole) =>
      part.length <= whole.length &&
      listEquals(part, Uint8List.sublistView(whole, 0, part.length));

  @override
  Future<void> writeString(String path, String content) {
    final target = normalizeVaultPath(path);
    return _journal.synchronized(() async {
      final PendingSave save;
      try {
        // 讀取時沒能復原的檔案不能再寫：新內容可能是根據壞掉的檔案算出來的，
        // 寫下去就連副本也救不回來
        if (!_settled &&
            (await _journal.pending(
              _inner.treeUri,
            )).any((s) => s.path == target)) {
          throw VaultStorageException(path, activeL10n.errUnfinishedSave);
        }
        save = await _journal.begin(_inner.treeUri, target, content);
      } on FileSystemException catch (e) {
        // 留不下副本（例如空間不足）就不存，原檔保持完整
        throw VaultStorageException(path, activeL10n.errPrepareSave(e.message));
      }
      try {
        await _inner.writeString(target, content);
      } catch (_) {
        _settled = false;
        rethrow;
      }
      try {
        await save.discard();
      } on FileSystemException catch (e) {
        // 已經存好了；留下的副本下次比對相同就會刪掉
        _settled = false;
        recordError(e, what: '刪除存檔副本失敗');
      }
    });
  }

  @override
  Future<bool> createIfMissing(String path, String content) async {
    await _settle();
    return _inner.createIfMissing(path, content);
  }

  @override
  Future<bool> createBytesIfMissing(String path, Uint8List bytes) async {
    await _settle();
    return _inner.createBytesIfMissing(path, bytes);
  }

  @override
  Future<bool> exists(String path) async {
    await _settle();
    return _inner.exists(path);
  }

  @override
  Future<bool> isDirectory(String path) async {
    await _settle();
    return _inner.isDirectory(path);
  }

  @override
  Future<List<VaultEntry>> list(String directory) async {
    await _settle();
    return _inner.list(directory);
  }

  @override
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]) async {
    await _settle();
    return _inner.listFilesRecursive(directory, includeHidden);
  }

  @override
  Future<String> readString(String path) async {
    await _settle();
    return _inner.readString(path);
  }

  @override
  Future<Uint8List> readBytes(String path) async {
    await _settle();
    return _inner.readBytes(path);
  }

  @override
  Future<VaultFileStat?> stat(String path) async {
    await _settle();
    return _inner.stat(path);
  }
}

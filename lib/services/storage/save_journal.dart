import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 一次還沒確認完成的存檔
class PendingSave {
  final File _file;
  final String path;
  final String content;
  final DateTime startedAt;

  const PendingSave._(this._file, this.path, this.content, this.startedAt);

  /// 這次存檔已經處理完，不再需要副本
  Future<void> discard() => _file.delete();
}

/// 存檔前先把新內容留一份在 App 的私有空間，存檔完成才刪掉。
/// App 在存檔途中被關掉時，下次就能從這裡知道哪個檔案可能沒寫完。
///
/// 整個 App 共用一個，讓存檔與復原依序進行（見 [synchronized]）。
class SaveJournal {
  final Future<Directory> Function() _directory;
  Future<void> _tail = Future.value();
  int _lastId = 0;

  SaveJournal(this._directory);

  /// 前一個動作結束後才執行 [action]
  Future<T> synchronized<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// 記下即將寫入的內容。寫到暫存檔再改名，不會留下只有一半的紀錄。
  Future<PendingSave> begin(String tree, String path, String content) async {
    final directory = await _directory();
    await directory.create(recursive: true);
    final now = DateTime.now();
    // 同一微秒也不重複，檔名順序就是存檔順序
    _lastId = now.microsecondsSinceEpoch > _lastId
        ? now.microsecondsSinceEpoch
        : _lastId + 1;
    final file = File(p.join(directory.path, '$_lastId.json'));
    final temp = File('${file.path}.tmp');
    try {
      await temp.writeAsString(
        jsonEncode({
          'tree': tree,
          'path': path,
          'content': content,
          'startedAt': now.millisecondsSinceEpoch,
        }),
        flush: true,
      );
      await temp.rename(file.path);
    } on FileSystemException {
      try {
        if (await temp.exists()) await temp.delete();
      } on FileSystemException {
        // 清不掉就算了，原本的錯誤比較重要
      }
      rethrow;
    }
    return PendingSave._(file, path, content, now);
  }

  /// 旅途資料夾 [tree] 還沒確認完成的存檔，由舊到新
  Future<List<PendingSave>> pending(String tree) async {
    final directory = await _directory();
    if (!await directory.exists()) return const [];
    final files = [
      await for (final f in directory.list())
        if (f is File && f.path.endsWith('.json')) f,
    ]..sort((a, b) => a.path.compareTo(b.path));
    final result = <PendingSave>[];
    for (final file in files) {
      final data = jsonDecode(await file.readAsString()) as Map;
      if (data['tree'] != tree) continue;
      result.add(
        PendingSave._(
          file,
          data['path'] as String,
          data['content'] as String,
          DateTime.fromMillisecondsSinceEpoch(data['startedAt'] as int),
        ),
      );
    }
    return result;
  }
}

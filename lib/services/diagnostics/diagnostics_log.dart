import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 診斷紀錄（設定頁「進階」）。存成 App 私有資料夾的一個文字檔，每行一筆：
/// `時間 [log] 內容` 或 `時間 [perf] 內容`。
///
/// - 「Log」開關：記錄全部（含 perf）。
/// - 「效能」開關：只記 perf。
/// - 兩個都關時完全不寫檔，呼叫端用 [perfActive] 判斷後再計時，沒有額外開銷。
///
/// 檔案超過 [maxBytes] 時捨棄最舊的幾行。寫入失敗一律吞掉：診斷功能不能影響 App，
/// 也不能再呼叫 debugPrint（debugPrint 本身會寫進這裡，會無限迴圈）。
class DiagnosticsLog {
  DiagnosticsLog({
    Future<File> Function()? fileProvider,
    DateTime Function()? now,
    this.maxBytes = 1024 * 1024,
    this.logEnabled = false,
    this.perfEnabled = false,
  }) : _fileProvider = fileProvider ?? defaultLogFile,
       _now = now ?? DateTime.now;

  final Future<File> Function() _fileProvider;
  final DateTime Function() _now;
  final int maxBytes;
  bool logEnabled;
  bool perfEnabled;

  Future<void> _queue = Future.value();

  /// 要不要記 perf：「Log」開著也會記
  bool get perfActive => perfEnabled || logEnabled;

  void log(String message) {
    if (logEnabled) _enqueue('log', message);
  }

  void perf(String message) {
    if (perfActive) _enqueue('perf', message);
  }

  void _enqueue(String tag, String message) {
    final line = '${_now().toIso8601String()} [$tag] $message';
    _queue = _queue.then((_) => _append(line)).catchError((Object _) {});
  }

  Future<void> _append(String line) async {
    final file = await _fileProvider();
    await file.parent.create(recursive: true);
    await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
    if (await file.length() > maxBytes) await _trim(file);
  }

  /// 留下最新的約 3/4：不要每寫一行就裁一次
  Future<void> _trim(File file) async {
    final lines = (await file.readAsString()).split('\n');
    int sizeOf(String line) => utf8.encode(line).length + 1;
    var total = lines.fold<int>(0, (sum, l) => sum + sizeOf(l));
    final target = maxBytes * 3 ~/ 4;
    var drop = 0;
    while (drop < lines.length - 1 && total > target) {
      total -= sizeOf(lines[drop]);
      drop++;
    }
    await file.writeAsString(lines.sublist(drop).join('\n'));
  }

  /// 目前的紀錄全文（沒有紀錄回傳空字串）
  Future<String> read() async {
    await _queue;
    try {
      final file = await _fileProvider();
      return await file.exists() ? await file.readAsString() : '';
    } catch (_) {
      return '';
    }
  }

  Future<void> clear() async {
    await _queue;
    try {
      final file = await _fileProvider();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

Future<File> defaultLogFile() async {
  final dir = await getApplicationSupportDirectory();
  return File(p.join(dir.path, 'diagnostics.log'));
}

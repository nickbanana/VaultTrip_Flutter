import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 診斷紀錄（設定頁「進階」）。存成 App 私有資料夾的一個文字檔，每行一筆：
/// `時間 [log] 內容` 或 `時間 [perf] 內容`。
///
/// - 「Log」開關：記錄全部（含 perf）。
/// - 「效能」開關：只記 perf。
/// - 兩個都關時不寫這個檔，呼叫端用 [perfActive] 判斷後再計時，沒有額外開銷。
/// - 錯誤（[error]）不看開關，一律記到另一個檔案：出錯當下多半沒開 Log，
///   放在一起也會被大量的 log、perf 擠掉。
///
/// 檔案超過 [maxBytes] 時捨棄最舊的幾行。寫入失敗一律吞掉：診斷功能不能影響 App，
/// 也不能再呼叫 debugPrint（debugPrint 本身會寫進這裡，會無限迴圈）。
class DiagnosticsLog {
  DiagnosticsLog({
    Future<File> Function()? fileProvider,
    Future<File> Function()? errorFileProvider,
    this.maxBytes = 1024 * 1024,
    this.maxErrorBytes = 256 * 1024,
    this.logEnabled = false,
    this.perfEnabled = false,
  }) : _fileProvider = fileProvider ?? defaultLogFile,
       _errorFileProvider = errorFileProvider ?? defaultErrorFile;

  final Future<File> Function() _fileProvider;
  final Future<File> Function() _errorFileProvider;
  final int maxBytes;
  final int maxErrorBytes;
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

  String? _lastError;
  DateTime _lastErrorAt = DateTime(0);

  /// 不管開關都記。畫面重畫時同一個錯誤可能連續出現，10 秒內重複的只記一次
  void error(String message) {
    final now = DateTime.now();
    if (message == _lastError &&
        now.difference(_lastErrorAt) < const Duration(seconds: 10)) {
      return;
    }
    _lastError = message;
    _lastErrorAt = now;
    _enqueue('error', message, _errorFileProvider, maxErrorBytes);
  }

  void _enqueue(
    String tag,
    String message, [
    Future<File> Function()? fileProvider,
    int? limit,
  ]) {
    final line = '${DateTime.now().toIso8601String()} [$tag] $message';
    _queue = _queue
        .then(
          (_) =>
              _append(line, fileProvider ?? _fileProvider, limit ?? maxBytes),
        )
        .catchError((Object _) {});
  }

  Future<void> _append(
    String line,
    Future<File> Function() fileProvider,
    int limit,
  ) async {
    final file = await fileProvider();
    await file.parent.create(recursive: true);
    await file.writeAsString('$line\n', mode: FileMode.append, flush: true);
    if (await file.length() > limit) await _trim(file, limit);
  }

  /// 留下最新的約 3/4：不要每寫一行就裁一次
  Future<void> _trim(File file, int limit) async {
    final lines = (await file.readAsString()).split('\n');
    int sizeOf(String line) => utf8.encode(line).length + 1;
    var total = lines.fold<int>(0, (sum, l) => sum + sizeOf(l));
    final target = limit * 3 ~/ 4;
    var drop = 0;
    while (drop < lines.length - 1 && total > target) {
      total -= sizeOf(lines[drop]);
      drop++;
    }
    await file.writeAsString(lines.sublist(drop).join('\n'));
  }

  /// 目前的紀錄全文，錯誤排在最前面（沒有紀錄回傳空字串）
  Future<String> read() async {
    await _queue;
    final errors = await _readFile(_errorFileProvider);
    final log = await _readFile(_fileProvider);
    return [
      if (errors.isNotEmpty) '=== 錯誤 ===\n$errors',
      if (log.isNotEmpty) errors.isEmpty ? log : '=== Log ===\n$log',
    ].join('\n');
  }

  Future<String> _readFile(Future<File> Function() fileProvider) async {
    try {
      final file = await fileProvider();
      return await file.exists() ? await file.readAsString() : '';
    } catch (_) {
      return '';
    }
  }

  Future<void> clear() async {
    await _queue;
    _lastError = null;
    for (final provider in [_fileProvider, _errorFileProvider]) {
      try {
        final file = await provider();
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}

Future<File> defaultLogFile() => _supportFile('diagnostics.log');

Future<File> defaultErrorFile() => _supportFile('errors.log');

Future<File> _supportFile(String name) async =>
    File(p.join((await getApplicationSupportDirectory()).path, name));

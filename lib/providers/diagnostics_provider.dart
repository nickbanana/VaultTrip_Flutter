import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/services/diagnostics/diagnostics_log.dart';

const String _logKey = 'diagnostics_log';
const String _perfKey = 'diagnostics_perf';

/// 讀取儲存的開關並建立紀錄物件。在 `runApp` 之前呼叫，啟動過程也能記。
Future<DiagnosticsLog> loadDiagnosticsLog() async {
  try {
    final prefs = SharedPreferencesAsync();
    return DiagnosticsLog(
      logEnabled: await prefs.getBool(_logKey) ?? false,
      perfEnabled: await prefs.getBool(_perfKey) ?? false,
    );
  } catch (e) {
    debugPrint('讀取診斷開關失敗：$e');
    return DiagnosticsLog();
  }
}

/// 紀錄物件；`main()` 以 override 帶入，測試不帶入則是兩個開關都關的實體。
final diagnosticsLogProvider = Provider<DiagnosticsLog>(
  (ref) => DiagnosticsLog(),
);

typedef DiagnosticsFlags = ({bool log, bool perf});

class DiagnosticsNotifier extends Notifier<DiagnosticsFlags> {
  @override
  DiagnosticsFlags build() {
    final log = ref.read(diagnosticsLogProvider);
    return (log: log.logEnabled, perf: log.perfEnabled);
  }

  Future<void> setLog(bool value) async {
    ref.read(diagnosticsLogProvider).logEnabled = value;
    state = (log: value, perf: state.perf);
    await _save(_logKey, value);
  }

  Future<void> setPerf(bool value) async {
    ref.read(diagnosticsLogProvider).perfEnabled = value;
    state = (log: state.log, perf: value);
    await _save(_perfKey, value);
  }

  Future<void> _save(String key, bool value) async {
    try {
      await SharedPreferencesAsync().setBool(key, value);
    } catch (e) {
      debugPrint('儲存診斷開關失敗：$e');
    }
  }
}

final diagnosticsProvider =
    NotifierProvider<DiagnosticsNotifier, DiagnosticsFlags>(
      DiagnosticsNotifier.new,
    );

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/diagnostics/diagnostics_log.dart';
import 'package:vault_trip/states/settings_state.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  late Directory dir;
  late File logFile;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vault_trip_diag');
    logFile = File(p.join(dir.path, 'sub', 'diagnostics.log'));
  });
  tearDown(() => dir.delete(recursive: true));

  DiagnosticsLog make({bool log = false, bool perf = false, int max = 1024}) =>
      DiagnosticsLog(
        fileProvider: () async => logFile,
        logEnabled: log,
        perfEnabled: perf,
        maxBytes: max,
      );

  test('兩個開關都關：不寫檔', () async {
    final l = make();
    l.log('a');
    l.perf('b');
    expect(await l.read(), '');
    expect(logFile.existsSync(), isFalse);
  });

  test('只開效能：只記 perf', () async {
    final l = make(perf: true);
    l.log('一般');
    l.perf('計時');
    final text = await l.read();
    expect(text, contains('[perf] 計時'));
    expect(text, isNot(contains('一般')));
  });

  test('開 Log：全部都記，含 perf', () async {
    final l = make(log: true);
    l.log('一般');
    l.perf('計時');
    final text = await l.read();
    expect(text, contains('[log] 一般'));
    expect(text, contains('[perf] 計時'));
  });

  test('超過上限捨棄最舊的，留下最新的', () async {
    final l = make(log: true, max: 400);
    for (var i = 0; i < 30; i++) {
      l.log('第$i筆');
    }
    final text = await l.read();
    expect(text.length, lessThanOrEqualTo(400));
    expect(text, contains('第29筆'));
    expect(text, isNot(contains('第0筆')));
  });

  test('清除紀錄', () async {
    final l = make(log: true);
    l.log('x');
    expect(await l.read(), isNotEmpty);
    await l.clear();
    expect(await l.read(), '');
  });

  test('開關會同步到紀錄物件', () async {
    final l = make();
    final container = ProviderContainer.test(
      overrides: [diagnosticsLogProvider.overrideWithValue(l)],
    );
    await container.read(diagnosticsProvider.notifier).setPerf(true);
    expect(l.perfEnabled, isTrue);
    expect(container.read(diagnosticsProvider), (log: false, perf: true));
    await container.read(diagnosticsProvider.notifier).setLog(true);
    expect(l.logEnabled, isTrue);
  });

  test('重新解析時記錄 perf 計時', () async {
    final vault = Directory(p.join(dir.path, 'vault'))..createSync();
    File(p.join(vault.path, '上野.md')).writeAsStringSync('上野');
    final l = make(perf: true);
    final container = ProviderContainer.test(
      overrides: [
        diagnosticsLogProvider.overrideWithValue(l),
        settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async =>
              File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
        ),
      ],
    );
    await container.read(parsedNotesProvider.future);
    expect(await l.read(), contains('[perf] 重新解析 1 檔'));
  });
}

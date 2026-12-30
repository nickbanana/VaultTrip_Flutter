import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/diagnostics/diagnostics_log.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';

import 'support/fakes.dart';

void main() {
  late Directory dir;
  late File logFile;
  late File errorFile;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vault_trip_diag');
    logFile = File(p.join(dir.path, 'sub', 'diagnostics.log'));
    errorFile = File(p.join(dir.path, 'sub', 'errors.log'));
  });
  tearDown(() => dir.delete(recursive: true));

  DiagnosticsLog make({bool log = false, bool perf = false, int max = 1024}) =>
      DiagnosticsLog(
        fileProvider: () async => logFile,
        errorFileProvider: () async => errorFile,
        maxErrorBytes: 400,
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

  test('錯誤：開關都關也記，存在另一個檔案', () async {
    final l = make();
    l.error('存檔失敗');
    expect(await l.read(), contains('[error] 存檔失敗'));
    expect(errorFile.existsSync(), isTrue);
    expect(logFile.existsSync(), isFalse);
  });

  test('錯誤不會被大量的 log 擠掉，分享時排在最前面；一起清除', () async {
    final l = make(log: true, max: 400);
    l.error('存檔失敗');
    for (var i = 0; i < 30; i++) {
      l.log('第$i筆');
    }
    final text = await l.read();
    expect(text, startsWith('=== 錯誤 ==='));
    expect(text, contains('存檔失敗'));
    expect(text, contains('第29筆'));
    await l.clear();
    expect(await l.read(), '');
  });

  test('錯誤：連續重複的只記一次，檔案有上限', () async {
    final l = make();
    l.error('同一個');
    l.error('同一個');
    expect('同一個'.allMatches(await l.read()), hasLength(1));
    for (var i = 0; i < 30; i++) {
      l.error('第$i個');
    }
    expect(await l.read(), contains('第29個'));
    expect(errorFile.lengthSync(), lessThanOrEqualTo(400));
  });

  test('recordError：記下在做什麼、錯誤種類與堆疊', () {
    final seen = <String>[];
    errorSink = seen.add;
    addTearDown(() => errorSink = null);
    recordError(const FormatException('壞掉'), what: '儲存失敗');
    expect(seen.single, startsWith('儲存失敗：FormatException：'));
    expect(seen.single, contains('diagnostics_test.dart'));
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
        settingsProvider.overrideWith(() => FakeSettings(vault.path)),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async => builtInSchemaSource,
        ),
      ],
    );
    await container.read(parsedNotesProvider.future);
    expect(await l.read(), contains('[perf] 重新解析 1 檔'));
  });
}

import '../support/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/app_update_provider.dart';
import 'package:vault_trip/services/update/app_update_backend.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';

class FakeUpdateBackend implements AppUpdateBackend {
  PlayUpdateStatus status;
  StartUpdateResult startResult;
  bool throwOnCheck;
  int checks = 0;
  int starts = 0;
  int completes = 0;

  FakeUpdateBackend({
    this.status = PlayUpdateStatus.none,
    this.startResult = StartUpdateResult.started,
    this.throwOnCheck = false,
  });

  @override
  bool get supported => true;
  @override
  Future<PlayUpdateStatus> check() async {
    checks++;
    if (throwOnCheck) throw Exception('not from play');
    return status;
  }

  @override
  Future<StartUpdateResult> startFlexible() async {
    starts++;
    return startResult;
  }

  @override
  Future<void> complete() async => completes++;
}

Future<void> _pump(
  WidgetTester tester,
  AppUpdateBackend backend, {
  bool skipRetry = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appUpdateBackendProvider.overrideWithValue(backend)],
      child: MaterialApp(
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: const [Locale('zh', 'TW')],
        locale: testLocale,

        home: UpdateCheck(
          child: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                key: const Key('manual'),
                onPressed: () => checkForAppUpdate(
                  ref,
                  ScaffoldMessenger.of(context),
                  manual: true,
                ),
                child: const Text('手動檢查'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  // 啟動檢查查不到會隔幾秒再查一次：先讓它跑完，免得留著沒結束的計時器
  if (skipRetry) await tester.pump(const Duration(seconds: 6));
}

void main() {
  testWidgets('啟動時沒有新版：不出聲', (tester) async {
    final backend = FakeUpdateBackend();
    await _pump(tester, backend);
    expect(backend.checks, 2); // 啟動後隔幾秒再查一次
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('啟動時第一次查不到、隔幾秒再查才有新版：還是會提示', (tester) async {
    final backend = FakeUpdateBackend();
    await _pump(tester, backend, skipRetry: false);
    expect(find.byType(SnackBar), findsNothing);
    backend.status = PlayUpdateStatus.available;
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    expect(find.text('有新版本可以更新'), findsOneWidget);
  });

  testWidgets('啟動時查詢失敗（非 Play 安裝）：不出聲、不當掉', (tester) async {
    final backend = FakeUpdateBackend(throwOnCheck: true);
    await _pump(tester, backend);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('有新版：提示 → 更新 → 下載完 → 重新啟動才安裝', (tester) async {
    final backend = FakeUpdateBackend(status: PlayUpdateStatus.available);
    await _pump(tester, backend);
    expect(find.text('有新版本可以更新'), findsOneWidget);
    expect(backend.starts, 0);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    expect(backend.starts, 1);
    expect(backend.completes, 0);
    expect(find.text('新版本已下載完成'), findsOneWidget);

    await tester.tap(find.text('重新啟動'));
    await tester.pump();
    expect(backend.completes, 1);
  });

  testWidgets('使用者在 Play 對話框按取消：不再提示', (tester) async {
    final backend = FakeUpdateBackend(
      status: PlayUpdateStatus.available,
      startResult: StartUpdateResult.declined,
    );
    await _pump(tester, backend);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    expect(find.text('新版本已下載完成'), findsNothing);
    expect(find.text('更新失敗，請稍後再試'), findsNothing);
  });

  testWidgets('下載失敗：說明失敗', (tester) async {
    final backend = FakeUpdateBackend(
      status: PlayUpdateStatus.available,
      startResult: StartUpdateResult.failed,
    );
    await _pump(tester, backend);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    expect(find.text('更新失敗，請稍後再試'), findsOneWidget);
  });

  testWidgets('上次已下載完還沒安裝：啟動就問要不要重新啟動', (tester) async {
    final backend = FakeUpdateBackend(status: PlayUpdateStatus.downloaded);
    await _pump(tester, backend);
    expect(find.text('新版本已下載完成'), findsOneWidget);
  });

  testWidgets('回到 app 時，只有已下載完才提示', (tester) async {
    final backend = FakeUpdateBackend();
    await _pump(tester, backend);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);

    backend.status = PlayUpdateStatus.available;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);

    backend.status = PlayUpdateStatus.downloaded;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text('新版本已下載完成'), findsOneWidget);
  });

  testWidgets('手動檢查：最新版與失敗都會說明', (tester) async {
    final backend = FakeUpdateBackend();
    await _pump(tester, backend);
    await tester.tap(find.byKey(const Key('manual')));
    await tester.pump();
    await tester.pump();
    expect(find.text('已經是最新版'), findsOneWidget);

    backend.throwOnCheck = true;
    ScaffoldMessenger.of(
      tester.element(find.byKey(const Key('manual'))),
    ).clearSnackBars();
    await tester.pump();
    await tester.tap(find.byKey(const Key('manual')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('無法檢查更新'), findsOneWidget);
  });
}

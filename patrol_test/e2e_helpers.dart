import 'package:patrol/patrol.dart';
import 'package:vault_trip/main.dart' as app;

/// e2e 用的旅途資料夾：由 `scripts/e2e/seed.sh` 放在手機／模擬器內部儲存空間的最上層。
const e2eFolderName = 'VaultTripE2E';

/// 啟動 App（等同 main()）。
Future<void> launchApp(PatrolIntegrationTester $) async {
  await app.main();
  await $.pumpAndSettle();
}

/// 目前畫面的原生 UI 階層（文字、描述、resource id），出錯時附在訊息裡，
/// 方便調整各步驟的選擇器。
Future<String> dumpNativeTree(PatrolIntegrationTester $) async {
  final buffer = StringBuffer();
  void walk(AndroidNativeView v, int depth) {
    final text = v.text ?? '';
    final desc = v.contentDescription ?? '';
    final id = v.resourceName ?? '';
    if (text.isNotEmpty || desc.isNotEmpty || v.isClickable) {
      buffer.writeln(
        '${'  ' * depth}${v.className?.split('.').last} '
        'text="$text" desc="$desc" id="$id"${v.isClickable ? ' [click]' : ''}',
      );
    }
    for (final c in v.children) {
      walk(c, depth + 1);
    }
  }

  try {
    final response = await $.platform.android.getNativeViews(null);
    for (final root in response.roots) {
      walk(root, 0);
    }
  } catch (e) {
    buffer.writeln('（無法取得原生 UI 階層：$e）');
  }
  return buffer.toString();
}

/// 試著依序點候選的原生元件，點到第一個存在的就返回；都沒有就丟錯。
/// 各廠牌／系統版本的系統選擇器文字不同，所以每個步驟給多個候選。
Future<void> tapNativeAny(
  PatrolIntegrationTester $,
  String what,
  List<AndroidSelector> candidates, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  Object? lastError;
  for (final selector in candidates) {
    try {
      await $.platform.android.tap(selector, timeout: timeout);
      return;
    } catch (e) {
      lastError = e;
    }
  }
  throw StateError(
    '找不到原生元件「$what」：$lastError\n--- 原生 UI ---\n${await dumpNativeTree($)}',
  );
}

/// 在設定頁按「選擇旅途資料夾」，並用 Android 的系統選擇器（SAF）選
/// 內部儲存空間最上層的 [e2eFolderName]。
Future<void> pickE2eFolder(PatrolIntegrationTester $) async {
  await $('設定').tap();
  await $('選擇旅途資料夾').tap();

  // 系統的資料夾選擇器：開側邊欄 → 選內部儲存空間 → 進資料夾 → 使用此資料夾 → 允許
  await tapNativeAny($, '開啟側邊欄', [
    AndroidSelector(contentDescription: 'Show roots'),
    AndroidSelector(contentDescription: '顯示根目錄'),
  ]);
  await tapNativeAny($, '內部儲存空間', [
    AndroidSelector(textContains: 'sdk_gphone'),
    AndroidSelector(textContains: 'Android SDK'),
    AndroidSelector(text: 'Internal storage'),
    AndroidSelector(text: '內部儲存空間'),
  ]);
  await tapNativeAny($, '旅途資料夾', [AndroidSelector(text: e2eFolderName)]);
  await tapNativeAny($, '使用此資料夾', [
    AndroidSelector(text: 'USE THIS FOLDER'),
    AndroidSelector(text: 'Use this folder'),
    AndroidSelector(text: '使用這個資料夾'),
  ]);
  await tapNativeAny($, '允許存取', [
    AndroidSelector(text: 'ALLOW'),
    AndroidSelector(text: 'Allow'),
    AndroidSelector(text: '允許'),
  ]);
  await $.pumpAndSettle();
}

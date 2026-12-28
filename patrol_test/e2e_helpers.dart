import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/main.dart' as app;

/// e2e 用的旅途資料夾：由 `scripts/e2e/seed.sh` 放在手機／模擬器內部儲存空間的最上層。
// 名字用 AAA_ 開頭，排在系統選擇器清單最前面，不用捲動就找得到。
const e2eFolderName = 'AAA_VaultTripE2E';

/// 啟動 App（等同 main()）。
///
/// 介面語言固定繁體中文：測試用中文文字找元件，而 App 預設跟隨系統，
/// 在英文系統（例如 CI 的模擬器）會顯示英文。
Future<void> launchApp(PatrolIntegrationTester $) async {
  await SharedPreferencesAsync().setString('app_language', 'zh');
  await app.main();
  await $.pumpAndSettle();
}

/// CI 的模擬器偶爾慢到系統跳出「某某 App 沒有回應」（例如桌面），
/// 有的話按「等待」，避免擋住後面的原生操作。
/// 沒有跳出時會白等 2 秒，所以只在原生操作找不到目標時才呼叫。
Future<void> dismissSystemNotResponding(PatrolIntegrationTester $) async {
  try {
    await $.platform.android.tap(
      AndroidSelector(resourceName: 'android:id/aerr_wait'),
      timeout: const Duration(seconds: 2),
    );
  } catch (_) {
    // 沒有跳出，正常
  }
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
/// 各廠牌／系統版本的系統選擇器文字不同，所以每個步驟給多個候選；
/// 不存在的候選每個要等滿 [timeout]，CI 模擬器會中的放最前面。
/// 全部找不到時，可能被「沒有回應」對話框蓋住，關掉後再試一輪。
Future<void> tapNativeAny(
  PatrolIntegrationTester $,
  String what,
  List<AndroidSelector> candidates, {
  Duration timeout = const Duration(seconds: 8),
}) async {
  Object? lastError;
  for (var round = 0; round < 2; round++) {
    if (round > 0) await dismissSystemNotResponding($);
    for (final selector in candidates) {
      try {
        await $.platform.android.tap(selector, timeout: timeout);
        return;
      } catch (e) {
        lastError = e;
      }
    }
  }
  throw StateError(
    '找不到原生元件「$what」：$lastError\n--- 原生 UI ---\n${await dumpNativeTree($)}',
  );
}

/// 在設定頁按「選擇旅途資料夾」，並用 Android 的系統選擇器（SAF）選
/// 內部儲存空間最上層的 [e2eFolderName]。
///
/// 手機的系統選擇器可能是別的語言、別的畫面：文字候選含多種語言，並盡量用
/// resource id（與語言無關）。真的對不上時，錯誤訊息會附上原生 UI 階層；
/// 手機上也可以先在 `.e2e` App 手動選好資料夾，再用保留資料的方式跑（見 docs/e2e.md），
/// 這時已選好就直接略過。
Future<void> pickE2eFolder(PatrolIntegrationTester $) async {
  await $('設定').tap();
  if (await _alreadyPicked($)) return;
  await $('選擇旅途資料夾').tap();

  // 系統的資料夾選擇器：進資料夾 → 使用此資料夾 → 允許
  // （模擬器的選擇器預設就開在內部儲存空間最上層；手機會開在上次用過的資料夾，
  // 例如平常的旅途資料夾，要先點路徑列的第一層回到最上層）
  await _pickerToTopLevel($);
  await tapNativeAny($, '旅途資料夾', [AndroidSelector(text: e2eFolderName)]);
  print('--- 選擇器：進入資料夾後的原生 UI ---\n${await dumpNativeTree($)}');
  // 只點啟用中的按鈕：還停在儲存空間最上層時按鈕是停用的，等進了資料夾才點
  await tapNativeAny($, '使用此資料夾', [
    AndroidSelector(textContains: 'USE THIS', isEnabled: true),
    AndroidSelector(textContains: 'Use this', isEnabled: true),
    AndroidSelector(textContains: '使用這個', isEnabled: true),
    AndroidSelector(textContains: '使用此', isEnabled: true),
    AndroidSelector(textContains: '使用本', isEnabled: true),
    AndroidSelector(
      resourceName: 'com.google.android.documentsui:id/button_pick',
      isEnabled: true,
    ),
    AndroidSelector(
      resourceName: 'com.android.documentsui:id/button_pick',
      isEnabled: true,
    ),
  ]);
  await tapNativeAny($, '允許存取', [
    AndroidSelector(resourceName: 'android:id/button1'),
    AndroidSelector(text: 'ALLOW'),
    AndroidSelector(text: 'Allow'),
    AndroidSelector(text: '允許'),
    AndroidSelector(text: '允许'),
  ]);
  await $.pumpAndSettle();
}

/// 系統選擇器裡看不到 [e2eFolderName] 時，點路徑列的第一層回到儲存空間最上層。
Future<void> _pickerToTopLevel(PatrolIntegrationTester $) async {
  try {
    await $.platform.android.waitUntilVisible(
      AndroidSelector(text: e2eFolderName),
      timeout: const Duration(seconds: 5),
    );
    return;
  } catch (_) {
    // 不在最上層
  }
  try {
    await $.platform.android.tap(
      AndroidSelector(
        resourceName: 'com.google.android.documentsui:id/breadcrumb_text',
        instance: 0,
      ),
      timeout: const Duration(seconds: 5),
    );
  } catch (_) {
    // 沒有路徑列：交給後面的步驟回報，錯誤訊息會附原生 UI 階層
  }
}

/// 設定頁已經顯示 e2e 資料夾（手機上手動選過、且保留了 App 資料）。
Future<bool> _alreadyPicked(PatrolIntegrationTester $) async {
  return $(RegExp(e2eFolderName)).exists;
}

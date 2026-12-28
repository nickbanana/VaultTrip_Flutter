import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/app_update_provider.dart';
import 'package:vault_trip/services/update/app_update_backend.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 查 Google Play 有沒有新版，用 SnackBar 提示。
///
/// 採彈性更新（flexible）：在背景下載，使用者可以繼續用，下載完再問要不要重新啟動。
/// 不用立即更新（immediate）：它會整個畫面擋住，這個 app 沒有「不更新就不能用」的需求，
/// 而且使用者可能正拿著它在旅途中看行程。
///
/// [manual] 為 true（設定頁的按鈕）時，已是最新或查詢失敗也會說明；
/// 啟動時的自動檢查則只在有新版時才出聲。
///
/// [retryAfter] 大於零時，第一次查不到新版或查詢失敗，會等這麼久再查一次：
/// Play 的更新資訊有時剛啟動還沒更新（手動檢查查得到、啟動卻沒提示）。
Future<void> checkForAppUpdate(
  WidgetRef ref,
  ScaffoldMessengerState messenger, {
  bool manual = false,
  Duration retryAfter = Duration.zero,
}) async {
  final l10n = AppLocalizations.of(messenger.context);
  final backend = ref.read(appUpdateBackendProvider);
  if (!backend.supported) {
    if (manual) _say(messenger, l10n.updateUnsupportedPlatform);
    return;
  }
  PlayUpdateStatus? status;
  try {
    status = await backend.check();
  } catch (e) {
    debugPrint('檢查更新失敗：$e');
  }
  if ((status == null || status == PlayUpdateStatus.none) &&
      retryAfter > Duration.zero) {
    await Future<void>.delayed(retryAfter);
    status = null;
    try {
      status = await backend.check();
    } catch (e) {
      debugPrint('再次檢查更新失敗：$e');
    }
  }
  if (status == null) {
    // 不是從 Google Play 安裝的版本（debug、側載）、沒有網路或 Play 商店太舊都會到這裡
    if (manual) {
      _say(messenger, l10n.updateCheckFailed);
    }
    return;
  }
  switch (status) {
    case PlayUpdateStatus.none:
      if (manual) _say(messenger, l10n.updateUpToDate);
    case PlayUpdateStatus.downloaded:
      _offerRestart(backend, messenger);
    case PlayUpdateStatus.available:
      messenger.showSnackBar(
        SnackBar(
          key: const Key('update-available-snackbar'),
          content: Text(l10n.updateAvailable),
          duration: const Duration(seconds: 10),
          action: SnackBarAction(
            label: l10n.updateAction,
            onPressed: () => _download(backend, messenger),
          ),
        ),
      );
  }
}

Future<void> _download(
  AppUpdateBackend backend,
  ScaffoldMessengerState messenger,
) async {
  final l10n = AppLocalizations.of(messenger.context);
  try {
    final result = await backend.startFlexible();
    switch (result) {
      case StartUpdateResult.started:
        _offerRestart(backend, messenger);
      case StartUpdateResult.declined:
        break;
      case StartUpdateResult.failed:
        _say(messenger, l10n.updateFailed);
    }
  } catch (e) {
    debugPrint('下載更新失敗：$e');
    _say(messenger, l10n.updateFailed);
  }
}

/// 正在顯示（或排隊中）的「已下載完成」提示：每次回到 app 都會檢查，不要重複排
final _restartOffered = Expando<bool>();

void _offerRestart(AppUpdateBackend backend, ScaffoldMessengerState messenger) {
  final l10n = AppLocalizations.of(messenger.context);
  if (_restartOffered[messenger] ?? false) return;
  _restartOffered[messenger] = true;
  final offer = messenger.showSnackBar(
    SnackBar(
      key: const Key('update-downloaded-snackbar'),
      content: Text(l10n.updateDownloaded),
      // 不自動消失：關掉就沒有入口了（下次啟動才會再提示）
      duration: const Duration(days: 1),
      action: SnackBarAction(
        label: l10n.updateRestart,
        onPressed: () async {
          try {
            await backend.complete();
          } catch (e) {
            debugPrint('安裝更新失敗：$e');
            _say(messenger, l10n.updateInstallFailed);
          }
        },
      ),
    ),
  );
  offer.closed.whenComplete(() => _restartOffered[messenger] = null);
}

void _say(ScaffoldMessengerState messenger, String text) {
  messenger.showSnackBar(SnackBar(content: Text(text)));
}

/// 放在 app 最外層：啟動時檢查一次更新；回到 app 時，若上次已下載完、還沒安裝，再提示重新啟動。
class UpdateCheck extends ConsumerStatefulWidget {
  final Widget child;
  const UpdateCheck({super.key, required this.child});

  @override
  ConsumerState<UpdateCheck> createState() => _UpdateCheckState();
}

class _UpdateCheckState extends ConsumerState<UpdateCheck>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      checkForAppUpdate(
        ref,
        ScaffoldMessenger.of(context),
        retryAfter: const Duration(seconds: 5),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _promptIfDownloaded();
  }

  Future<void> _promptIfDownloaded() async {
    final backend = ref.read(appUpdateBackendProvider);
    if (!backend.supported) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (await backend.check() == PlayUpdateStatus.downloaded) {
        _offerRestart(backend, messenger);
      }
    } catch (e) {
      debugPrint('檢查更新失敗：$e');
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/locale_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/reminder_provider.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

/// 放在 app 最外層：讓待辦提醒的排程跟著檔案走。
/// - 筆記重新解析、提醒開關改變時對帳。
/// - 回到 app 時重新讀檔再對帳（同步進來的待辦變動、手機時區變了，都在這時更新）。
/// - 點通知時開對應的行程。
class ReminderSync extends ConsumerStatefulWidget {
  /// 開一頁（由主畫面決定開在分頁裡還是疊在最上面）
  final void Function(Route<void> route) openPage;
  final Widget child;
  const ReminderSync({super.key, required this.openPage, required this.child});

  @override
  ConsumerState<ReminderSync> createState() => _ReminderSyncState();
}

class _ReminderSyncState extends ConsumerState<ReminderSync>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final backend = ref.read(reminderBackendProvider);
    if (!backend.supported) return;
    try {
      await backend.init(_open);
      final launch = await backend.launchPath();
      if (launch != null) await _open(launch);
    } catch (e) {
      debugPrint('初始化通知失敗：$e');
      return;
    }
    await ref.read(reminderControllerProvider).sync();
  }

  Future<void> _open(String path) async {
    final state = await ref.read(parsedNotesProvider.future);
    final note = state.notes.where((n) => n.filePath == path).firstOrNull;
    if (note is! ItineraryNote || !mounted) return;
    widget.openPage(
      MaterialPageRoute<void>(
        builder: (_) => ItineraryDetailScreen(note: note),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!ref.read(reminderBackendProvider).supported) return;
    // 使用者可能剛從系統設定回來（開了精確鬧鐘）：重查，排程也會跟著重排
    ref.invalidate(exactAlarmsAllowedProvider);
    // 重新讀檔；解析完會觸發下面的 listen 對帳
    ref.read(parsedNotesProvider.notifier).updateNotes();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(parsedNotesProvider, (_, next) {
      if (next.hasValue) ref.read(reminderControllerProvider).sync();
    });
    ref.listen(languageProvider, (_, _) {
      ref.read(reminderControllerProvider).resyncForLanguage();
    });
    ref.listen(remindersEnabledProvider, (_, next) {
      if (next.hasValue) ref.read(reminderControllerProvider).sync();
    });
    return widget.child;
  }
}

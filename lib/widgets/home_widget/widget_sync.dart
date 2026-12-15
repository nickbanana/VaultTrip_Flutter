import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/widget_provider.dart';
import 'package:vault_trip/services/widget/widget_backend.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';

/// 放在 app 最外層：讓桌面小工具跟著行程走。
/// - 筆記重新解析時更新小工具（回到 app 時 [ReminderSync] 會重新讀檔，這裡跟著更新）。
/// - 點小工具時開對應的單日頁。
class WidgetSync extends ConsumerStatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  const WidgetSync({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  @override
  ConsumerState<WidgetSync> createState() => _WidgetSyncState();
}

class _WidgetSyncState extends ConsumerState<WidgetSync> {
  StreamSubscription<WidgetLaunchTarget>? _launches;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!ref.read(widgetBackendProvider).supported) return;
    _launches = HomeWidget.launches(
      decodeWidgetLaunch,
    ).listen(_open, onError: (Object e) => debugPrint('讀取小工具點擊失敗：$e'));
    ref.read(widgetControllerProvider).sync();
  }

  Future<void> _open(WidgetLaunchTarget target) async {
    final state = await ref.read(parsedNotesProvider.future);
    final note = state.notes
        .where((n) => n.filePath == target.path)
        .firstOrNull;
    final navigator = widget.navigatorKey.currentState;
    if (note is! ItineraryNote || navigator == null) return;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            DayScreen(note: note, section: target.section, index: target.index),
      ),
    );
  }

  @override
  void dispose() {
    _launches?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(parsedNotesProvider, (_, next) {
      if (next.hasValue) ref.read(widgetControllerProvider).sync();
    });
    return widget.child;
  }
}

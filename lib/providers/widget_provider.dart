import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/locale_provider.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/services/widget/widget_backend.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show collectCalendarDays;

/// 桌面小工具的系統端。只有 Android 有實作；其他平台與測試預設不做事，測試可以 override。
final widgetBackendProvider = Provider<WidgetBackend>(
  (ref) => const HomeWidgetBackend().supported
      ? const HomeWidgetBackend()
      : const NoopWidgetBackend(),
);

/// 把行程算成小工具的畫面表，交給系統端更新
class WidgetController {
  final Ref ref;
  WidgetController(this.ref);

  Future<void> _queue = Future.value();
  String? _lastSignature;

  /// 重新算出畫面表並更新小工具。同時多次呼叫會排隊依序做；失敗只記錄，不影響畫面。
  /// 桌面沒有放小工具、或畫面表和上次一樣就不做事。[clock] 供測試指定「現在」。
  Future<void> sync({DateTime Function() clock = DateTime.now}) {
    final run = _queue.then((_) => _sync(clock()));
    _queue = run.catchError((Object e) {
      debugPrint('更新桌面小工具失敗：$e');
    });
    return _queue;
  }

  Future<void> _sync(DateTime now) async {
    final backend = ref.read(widgetBackendProvider);
    if (!backend.supported) return;
    final parsed = await ref.read(parsedNotesProvider.future);
    final schema = (await ref.read(schemaStatusProvider.future)).schema;
    final days = collectCalendarDays(
      parsed.notes.whereType<ItineraryNote>(),
      schema,
    );
    final frames = planWidgetFrames(
      collectWidgetEntries(days),
      now,
      l10n: currentL10n(ref.read(languageProvider)),
    );
    final signature = [
      for (final f in frames)
        '${f.from.millisecondsSinceEpoch}|${f.header}|${f.title}|${f.timeLabel}'
            '|${widgetLaunchUri(f.entry)}',
    ].join('\n');
    if (signature == _lastSignature) return;
    if (!await backend.installed()) return;
    await backend.publish(frames);
    _lastSignature = signature;
  }
}

final widgetControllerProvider = Provider<WidgetController>(
  WidgetController.new,
);

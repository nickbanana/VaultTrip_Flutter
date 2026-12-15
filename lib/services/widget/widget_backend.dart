import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/widgets/home_widget/next_item_card.dart';

/// Android 端 `AppWidgetProvider` 的完整類別名稱（見 `NextItemWidgetProvider.kt`）
const String nextItemWidgetProvider =
    'io.github.nickbanana.vaulttrip.NextItemWidgetProvider';

/// SharedPreferences（home_widget 的資料區）裡存畫面表的 key
const String widgetFramesKey = 'next_item_frames';

/// 小工具被點時開的網址。[entry] 為 null 就只開 app。
Uri widgetLaunchUri(WidgetEntry? entry) => entry == null
    ? Uri(scheme: 'vaulttrip', host: 'home')
    : Uri(
        scheme: 'vaulttrip',
        host: 'day',
        queryParameters: {
          'path': entry.path,
          'section': entry.section,
          'index': '${entry.index}',
        },
      );

/// 單日頁的開啟位置（從小工具網址解出來）
typedef WidgetLaunchTarget = ({String path, String section, int index});

/// 解出 [widgetLaunchUri] 的單日頁位置；不是單日頁網址就回 null
WidgetLaunchTarget? decodeWidgetLaunch(Uri uri) {
  if (uri.scheme != 'vaulttrip' || uri.host != 'day') return null;
  final q = uri.queryParameters;
  final path = q['path'];
  final section = q['section'];
  final index = int.tryParse(q['index'] ?? '');
  if (path == null || section == null || index == null) return null;
  return (path: path, section: section, index: index);
}

/// 小工具的系統端。只有 Android 有實作；其他平台與測試預設不做事。
abstract class WidgetBackend {
  bool get supported;

  /// 桌面上有沒有放這個小工具；沒有就不必畫圖
  Future<bool> installed();

  /// 把 [frames] 各畫成一張圖，連同切換時間存進小工具的資料區、排好到時間更新，
  /// 並要求小工具重畫。
  Future<void> publish(List<WidgetFrame> frames);
}

class NoopWidgetBackend implements WidgetBackend {
  const NoopWidgetBackend();
  @override
  bool get supported => false;
  @override
  Future<bool> installed() async => false;
  @override
  Future<void> publish(List<WidgetFrame> frames) async {}
}

/// 用 `home_widget` 實作：畫面由 Dart 用 `renderFlutterWidget` 畫成 PNG，
/// 原生端（`NextItemWidgetProvider`）只依時間挑要貼哪一張。
class HomeWidgetBackend implements WidgetBackend {
  const HomeWidgetBackend();

  @override
  bool get supported => !kIsWeb && Platform.isAndroid;

  @override
  Future<bool> installed() async {
    final widgets = await HomeWidget.getInstalledWidgets();
    return widgets.isNotEmpty;
  }

  @override
  Future<void> publish(List<WidgetFrame> frames) async {
    final table = <Map<String, Object>>[];
    for (var i = 0; i < frames.length; i++) {
      final frame = frames[i];
      final image = await HomeWidget.renderFlutterWidget(
        NextItemCard(frame: frame),
        key: 'next_item_$i',
        logicalSize: widgetImageSize,
        pixelRatio: widgetImagePixelRatio,
      );
      table.add({
        'from': frame.from.millisecondsSinceEpoch,
        'image': image,
        'uri': widgetLaunchUri(frame.entry).toString(),
      });
    }
    await HomeWidget.saveWidgetData<String>(widgetFramesKey, jsonEncode(table));
    await HomeWidget.scheduleWidgetUpdates([
      for (final f in frames) f.from,
    ], qualifiedAndroidName: nextItemWidgetProvider);
    await HomeWidget.updateWidget(qualifiedAndroidName: nextItemWidgetProvider);
  }
}

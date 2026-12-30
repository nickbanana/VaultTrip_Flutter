import 'dart:io';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/widgets/map/day_route_map.dart';

import '../regressions/screen_harness.dart';

/// 把範例旅途複製到暫存資料夾
Vault sampleVault() {
  final vault = Vault.create();
  for (final f in Directory('docs/sample-trip').listSync().whereType<File>()) {
    f.copySync('${vault.dir.path}/${f.uri.pathSegments.last}');
  }
  return vault;
}

/// 用「地圖」檢視打開 [path] 的第 [index] 天
Future<void> openMapView(
  WidgetTester tester,
  Vault vault,
  int index, {
  String path = '行程-東京春遊.md',
  List<Override> extra = const [],
  Widget Function(Widget child)? wrap,
  Size size = const Size(900, 2400),
  double textScale = 1,
}) {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final screen = DayScreen(
    note: itineraryOf(vault.read(path), path),
    section: '📋 行程概要',
    index: index,
  );
  return vault.pump(
    tester,
    wrap?.call(screen) ?? screen,
    size: size,
    extra: [
      initialDayViewModeProvider.overrideWithValue(DayViewMode.map),
      ...extra,
    ],
  );
}

DayRouteMap routeMap(WidgetTester tester) =>
    tester.widget<DayRouteMap>(find.byType(DayRouteMap));

Map<String, String> pinLabels(WidgetTester tester) => {
  for (final p in routeMap(tester).pins) p.name: p.label,
};

String statusText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('day-status-text'))).data!;

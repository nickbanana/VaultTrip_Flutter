import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/states/settings_state.dart';

/// 內建 schema 的原文與解析結果
final builtInSchemaSource = File(
  'assets/schemas/trip_schema_v1.yml',
).readAsStringSync();
final builtInSchema = SchemaLoader().parse(builtInSchemaSource);

/// 固定的設定：旅途資料夾是 [vaultPath]，不給就是還沒選
class FakeSettings extends SettingsNotifier {
  final String? vaultPath;
  FakeSettings([this.vaultPath]);

  @override
  Future<SettingsState> build() async => SettingsState(vaultPath: vaultPath);
}

class _FakeMaps extends MethodChannelGoogleMapsFlutter {
  @override
  Future<void> updateGroundOverlays(
    GroundOverlayUpdates updates, {
    required int mapId,
  }) async {}
}

/// [useFakeGoogleMaps] 之後送到地圖原生端的呼叫（例如 `camera#animate`）
final List<MethodCall> mapCalls = [];

/// 有設定時，地圖要等它完成才算建立好
Completer<void>? mapReady;

/// 在 setUp 呼叫：有座標的景點會建立地圖的原生畫面，測試環境沒有實作，換成假的
void useFakeGoogleMaps() {
  mapCalls.clear();
  mapReady = null;
  final maps = GoogleMapsFlutterPlatform.instance;
  GoogleMapsFlutterPlatform.instance = _FakeMaps();
  addTearDown(() => GoogleMapsFlutterPlatform.instance = maps);
  final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
  void mock(
    MethodChannel channel,
    Future<Object?> Function(MethodCall) handler,
  ) {
    messenger.setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  mock(
    SystemChannels.platform_views,
    (call) async => switch (call.method) {
      'create' => 0,
      // 原生端回報實際大小
      'resize' => {
        'width': (call.arguments as Map)['width'],
        'height': (call.arguments as Map)['height'],
      },
      _ => null,
    },
  );
  // 地圖畫面的編號在整個測試檔裡遞增，每個畫面各用一個頻道
  for (var id = 0; id < 100; id++) {
    mock(MethodChannel('plugins.flutter.io/google_maps_$id'), (call) async {
      mapCalls.add(call);
      if (call.method == 'map#waitForMap') await mapReady?.future;
      return null;
    });
  }
}

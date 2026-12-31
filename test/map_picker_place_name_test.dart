import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/location/map_picker_screen.dart';

import 'support/fakes.dart';
import 'support/l10n.dart';

Widget _app(Widget home) => MaterialApp(
  localizationsDelegates: testLocalizationsDelegates,
  supportedLocales: const [Locale('zh', 'TW')],
  locale: testLocale,
  builder: legacyMaterialBridge,
  home: home,
);

void main() {
  testWidgets('有 placeName 時標題下方顯示地點名稱', (tester) async {
    useFakeGoogleMaps();
    await tester.pumpWidget(
      _app(
        const MapPickerScreen(
          placeName: '築地場外市場',
          fallbackCenter: LatLng(35.66, 139.77),
        ),
      ),
    );
    expect(find.byKey(const Key('map-picker-place-name')), findsOneWidget);
    expect(find.text('築地場外市場'), findsOneWidget);
    expect(find.byKey(const Key('map-picker-crosshair')), findsOneWidget);
  });

  testWidgets('沒有 placeName 時只有標題', (tester) async {
    useFakeGoogleMaps();
    await tester.pumpWidget(_app(const MapPickerScreen()));
    expect(find.byKey(const Key('map-picker-place-name')), findsNothing);
  });
}

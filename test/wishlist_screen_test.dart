import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  const sample = 'docs/sample-trip';
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_wishlist');
    addTearDown(() => vault.delete(recursive: true));
    for (final f in Directory(
      sample,
    ).listSync(recursive: true).whereType<File>()) {
      final rel = f.path.substring(sample.length + 1);
      File('${vault.path}/$rel')
        ..createSync(recursive: true)
        ..writeAsStringSync(f.readAsStringSync());
    }
  });

  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: const WishlistScreen(),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('依區域分組：景點-東京一組、「區域：」寫的川越一組', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('wishlist-region-景點-東京')), findsOneWidget);
    expect(find.byKey(const Key('wishlist-region-川越')), findsOneWidget);
    expect(find.byKey(const Key('wishlist-trip-谷根千散步')), findsOneWidget);
    expect(find.byKey(const Key('wishlist-trip-川越一日')), findsOneWidget);
    expect(find.text('4 個點'), findsOneWidget);
  });

  testWidgets('排進 3/15：那天多一行連回原檔，原檔不變，卡片標已排', (tester) async {
    final original = File('${vault.path}/待選行程/谷根千散步.md').readAsStringSync();
    await open(tester);
    await tester.tap(find.byKey(const Key('wishlist-schedule-谷根千散步')));
    await tester.pumpAndSettle();
    // 交通預設不勾，其他都勾
    final traffic = tester.widget<CheckboxListTile>(
      find.byKey(const Key('wishlist-place-交通')),
    );
    expect(traffic.value, isFalse);
    expect(find.byKey(const Key('wishlist-schedule-confirm')), findsOneWidget);
    await tester.tap(find.textContaining('3/15').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wishlist-schedule-confirm')));

    final file = File('${vault.path}/行程-東京春遊.md');
    for (var i = 0; i < 500; i++) {
      if (file.readAsStringSync().contains('[[谷根千散步]]')) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await settle(tester);
    final text = file.readAsStringSync();
    expect(text, contains('- [[谷根千散步]]\n  - [[景點-東京#上野公園|上野公園]]'));
    expect(text, contains('  - 根津神社'));
    expect(text, isNot(contains('  - 交通')));
    expect(File('${vault.path}/待選行程/谷根千散步.md').readAsStringSync(), original);

    // 預設只看還沒排的：已排的消失，關掉篩選看得到「已排 3/15」
    expect(find.byKey(const Key('wishlist-trip-谷根千散步')), findsNothing);
    await tester.tap(find.byKey(const Key('wishlist-only-unscheduled')));
    await tester.pumpAndSettle();
    expect(find.textContaining('已排 3/15'), findsOneWidget);
  });
}

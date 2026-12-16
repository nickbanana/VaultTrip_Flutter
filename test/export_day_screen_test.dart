import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/share/note_sharer.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

class _FakeSharer implements NoteSharer {
  final texts = <String>[];

  @override
  Future<void> shareText(String markdown, {required String title}) async =>
      texts.add(markdown);

  @override
  Future<void> shareFile(String markdown, {required String fileName}) async {}
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n'
    '- 08:00 早餐 **好吃**\n- 午餐 [菜單](https://example.com/menu)\n'
    '  - 花費：1200 午餐\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();

  testWidgets('單日頁匯出：預覽、切換欄位、分享與記住選項', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final vault = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('vault_trip_export'),
    ))!;
    addTearDown(() => vault.delete(recursive: true));
    File('${vault.path}/trip.md').writeAsStringSync(_trip);
    final note =
        SchemaParser(
              SchemaLoader().parse(schemaSource),
            ).parse(filePath: 'trip.md', content: _trip)
            as ItineraryNote;
    final sharer = _FakeSharer();
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    Future<void> settle() async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
          noteSharerProvider.overrideWithValue(sharer),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: DayScreen(note: note, section: '📋 行程概要', index: 0),
        ),
      ),
    );
    await settle();

    await tester.tap(find.byKey(const Key('day-export')));
    await settle();
    String preview() => tester
        .widget<SelectableText>(find.byKey(const Key('export-preview')))
        .data!;

    expect(preview(), contains('・08:00 早餐 好吃'));
    expect(preview(), contains('菜單 https://example.com/menu'));
    expect(preview(), isNot(contains('花費')));

    await tester.tap(find.byKey(const Key('export-times')));
    await settle();
    expect(preview(), contains('・早餐 好吃'));
    await tester.tap(find.byKey(const Key('export-expenses')));
    await settle();
    expect(preview(), contains('花費：1200 午餐'));

    await tester.tap(find.byKey(const Key('export-share')));
    await settle();
    expect(sharer.texts, hasLength(1));
    expect(sharer.texts.single, preview());

    await tester.tap(find.byKey(const Key('export-reset')));
    await settle();
    expect(preview(), contains('08:00'));
    expect(preview(), isNot(contains('花費')));
  });
}

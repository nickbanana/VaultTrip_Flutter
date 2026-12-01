import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';
import 'package:vault_trip/views/home/home_screen.dart';

class _FakeNotes extends ParsedNotesNotifier {
  final List<ParsedNote> notes;
  _FakeNotes(this.notes);

  @override
  Future<ParsedNotesState> build() async =>
      ParsedNotesState(isLoading: false, notes: notes);
}

class _FakeSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async =>
      const SettingsState(isLoading: false, vaultPath: '/trip');
}

class _NoVaultSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async => const SettingsState(isLoading: false);
}

void main() {
  final service = MarkdownParserService();
  final schemaSource = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  final generated = const SchemaTemplateAdapter().toTemplates(schema);
  final blueprints = service.analyzeTemplates(
    itineraryTplContent: generated.itinerary,
    itineraryDayTplContent: generated.itineraryDay,
    locationListTplContent: generated.locationList,
    locationItemTplContent: generated.locationItem,
  );
  // 範例行程只有 2025/03/01、2025/03/02 兩天
  final note = service.parseContent(
    filePath: 'itinerary_sample.md',
    content: File('test/fixtures/sample_trip/itinerary_sample.md').readAsStringSync(),
    allBlueprints: blueprints,
  );

  Future<void> pumpHome(WidgetTester tester, DateTime now) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings()),
          vaultStorageProvider.overrideWith((ref) async => const NoVaultStorage()),
          parsedNotesProvider.overrideWith(() => _FakeNotes([note])),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(home: HomeScreen(clock: () => now)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('行程第一天：今天與明天都有行程', (tester) async {
    await pumpHome(tester, DateTime(2025, 3, 1, 9, 30));
    expect(find.textContaining('今天  2025/3/1', findRichText: true), findsOneWidget);
    expect(find.textContaining('明天  2025/3/2', findRichText: true), findsOneWidget);
    expect(find.textContaining('2025/03/01'), findsWidgets);
    expect(find.textContaining('2025/03/02'), findsWidgets);
  });

  testWidgets('行程最後一天：明天已經沒有行程', (tester) async {
    await pumpHome(tester, DateTime(2025, 3, 2, 23, 0));
    expect(find.textContaining('2025/03/02（日）'), findsOneWidget);
    expect(find.textContaining('行程已結束'), findsOneWidget);
  });

  testWidgets('出發前：顯示距離第一天還有幾天', (tester) async {
    await pumpHome(tester, DateTime(2025, 2, 20));
    expect(find.textContaining('今天還沒出發，距離第一天（2025/3/1）還有 9 天'), findsOneWidget);
    expect(find.textContaining('明天還沒出發，距離第一天（2025/3/1）還有 8 天'), findsOneWidget);
  });

  testWidgets('出發前一天：明天就是第一天', (tester) async {
    await pumpHome(tester, DateTime(2025, 2, 28));
    expect(find.textContaining('今天還沒出發'), findsOneWidget);
    expect(find.textContaining('2025/03/01（六）'), findsOneWidget);
  });

  testWidgets('還沒選資料夾：顯示歡迎畫面與選擇按鈕', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _NoVaultSettings()),
          parsedNotesProvider.overrideWith(() => _FakeNotes(const [])),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('歡迎使用 Vault Trip'), findsOneWidget);
    expect(find.text('選擇旅途資料夾'), findsOneWidget);
    expect(find.text('今天'), findsNothing);
  });
}

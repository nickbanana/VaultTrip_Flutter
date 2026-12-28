import 'package:vault_trip/l10n/app_localizations.dart';
import '../support/l10n.dart';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/template_file_detector.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/views/settings/settings_screen.dart';
import 'package:vault_trip/widgets/settings/schema_status_card.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

import '../support/sync_vault.dart';
import '../support/fakes.dart';

const _builtInPath = 'assets/schemas/trip_schema_v1.yml';
const _legacyDir = 'test/fixtures/legacy_templates';
const _sampleDir = 'test/fixtures/sample_trip';

String _read(String path) => File(path).readAsStringSync();

ProviderContainer _container(String? vaultPath) {
  final container = ProviderContainer.test(
    overrides: [
      settingsProvider.overrideWith(() => FakeSettings(vaultPath)),
      builtInSchemaSourceProvider.overrideWith(
        (ref) async => _read(_builtInPath),
      ),
    ],
  );
  return container;
}

void main() {
  late Directory vault;
  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_schema_test');
    addTearDown(() => vault.delete(recursive: true));
  });
  File schemaFile() => File(p.join(vault.path, 'schema.yml'));

  group('schemaStatusProvider', () {
    test('尚未選擇資料夾：用內建 schema', () async {
      final status = await _container(null).read(schemaStatusProvider.future);
      expect(status.origin, SchemaOrigin.builtIn);
      expect(status.fileMissing, isFalse);
      expect(status.error, isNull);
    });

    test('資料夾沒有 schema.yml：用內建 schema，標示缺檔，而且不會自己建立檔案', () async {
      final status = await _container(
        vault.path,
      ).read(schemaStatusProvider.future);
      expect(status.origin, SchemaOrigin.builtIn);
      expect(status.fileMissing, isTrue);
      expect(schemaFile().existsSync(), isFalse);
    });

    test('資料夾有有效的 schema.yml：採用它', () async {
      schemaFile().writeAsStringSync(
        _read(_builtInPath).replaceFirst('"🏨 住宿"', '"🏨 住宿（訂房）"'),
      );
      final status = await _container(
        vault.path,
      ).read(schemaStatusProvider.future);
      expect(status.origin, SchemaOrigin.folder);
      expect(status.error, isNull);
      expect(status.schema.placeList.sections.first.heading, '🏨 住宿（訂房）');
    });

    test('schema.yml 格式有誤：退回內建 schema、回報原因、原檔不被改動', () async {
      const broken = 'schema_version: 1\nnotes: oops\n';
      schemaFile().writeAsStringSync(broken);
      final status = await _container(
        vault.path,
      ).read(schemaStatusProvider.future);
      expect(status.origin, SchemaOrigin.builtIn);
      expect(status.error, contains('notes'));
      expect(schemaFile().readAsStringSync(), broken);
    });

    test('schema.yml 不是有效的文字編碼：退回內建 schema、不丟例外', () async {
      schemaFile().writeAsBytesSync([0xff, 0xfe, 0xfd]);
      final status = await _container(
        vault.path,
      ).read(schemaStatusProvider.future);
      expect(status.origin, SchemaOrigin.builtIn);
      expect(status.error, isNotNull);
    });
  });

  group('SchemaActions.createFolderSchema', () {
    test('建立內建 schema，之後狀態變成採用資料夾', () async {
      final container = _container(vault.path);
      expect(
        (await container.read(schemaStatusProvider.future)).fileMissing,
        isTrue,
      );

      final created = await container
          .read(schemaActionsProvider)
          .createFolderSchema();
      expect(created, isTrue);
      expect(schemaFile().readAsStringSync(), _read(_builtInPath));

      final status = await container.read(schemaStatusProvider.future);
      expect(status.origin, SchemaOrigin.folder);
    });

    test('已有 schema.yml 時不覆蓋', () async {
      schemaFile().writeAsStringSync('mine');
      final created = await _container(
        vault.path,
      ).read(schemaActionsProvider).createFolderSchema();
      expect(created, isFalse);
      expect(schemaFile().readAsStringSync(), 'mine');
    });
  });

  group('依資料夾的 schema 解析', () {
    test('端到端：依資料夾的 schema 解析筆記，並略過舊版模板檔', () async {
      schemaFile().writeAsStringSync(
        _read(_builtInPath).replaceFirst('"🏨 住宿"', '"🏨 住宿（訂房）"'),
      );
      File(p.join(vault.path, '景點.md')).writeAsStringSync(
        _read(
          '$_sampleDir/location_list_sample.md',
        ).replaceFirst('## 🏨 住宿', '## 🏨 住宿（訂房）'),
      );
      Directory(p.join(vault.path, '舊模板')).createSync();
      for (final name in [
        'itinerary',
        'itinerary_day',
        'location_list',
        'location_item',
      ]) {
        File(
          p.join(vault.path, '舊模板', '$name.md'),
        ).writeAsStringSync(_read('$_legacyDir/$name.md'));
      }

      final state = await _container(
        vault.path,
      ).read(parsedNotesProvider.future);

      expect(state.notes.map((n) => p.basename(n.filePath)), ['景點.md']);
      final note = state.notes.single as LocationNote;
      expect((note.data['🏨 住宿（訂房）'] as List).length, 1);
    });
  });

  group('TemplateFileDetector', () {
    const detector = TemplateFileDetector();
    final schema = SchemaLoader().parse(_read(_builtInPath));
    final markers = detector.markersOf(schema);

    test('舊版四份模板都會被認出', () {
      for (final name in [
        'itinerary',
        'itinerary_day',
        'location_list',
        'location_item',
      ]) {
        expect(
          detector.looksLikeTemplate(_read('$_legacyDir/$name.md'), markers),
          isTrue,
          reason: name,
        );
      }
    });

    test('一般的行程與景點筆記不會被誤判', () {
      for (final name in [
        'itinerary_sample.md',
        'location_list_sample.md',
        'location_list_budget_sample.md',
      ]) {
        expect(
          detector.looksLikeTemplate(_read('$_sampleDir/$name'), markers),
          isFalse,
          reason: name,
        );
      }
    });
  });

  group('SchemaStatusCard', () {
    final schema = SchemaLoader().parse(_read(_builtInPath));

    Future<void> pump(
      WidgetTester tester,
      SchemaStatus status, {
      bool hasVault = true,
    }) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: const [Locale('zh', 'TW')],
        locale: testLocale,

        builder: legacyMaterialBridge,
        home: Scaffold(
          body: SchemaStatusCard(status: status, hasVault: hasVault),
        ),
      ),
    );

    testWidgets('採用資料夾的 schema：顯示版本，沒有建立按鈕', (tester) async {
      await pump(
        tester,
        SchemaStatus(schema: schema, origin: SchemaOrigin.folder),
      );
      expect(find.textContaining('版本 1'), findsOneWidget);
      expect(find.text('在資料夾建立 schema.yml'), findsNothing);
    });

    testWidgets('格式有誤：顯示原因與「不會覆蓋」，沒有建立按鈕', (tester) async {
      await pump(
        tester,
        SchemaStatus(
          schema: schema,
          origin: SchemaOrigin.builtIn,
          error: 'notes：必須是一組 key: value',
        ),
      );
      expect(find.textContaining('不會覆蓋'), findsOneWidget);
      expect(find.textContaining('notes：必須是一組'), findsOneWidget);
      expect(find.text('在資料夾建立 schema.yml'), findsNothing);
    });

    testWidgets('尚未選資料夾：提示先選資料夾', (tester) async {
      await pump(
        tester,
        SchemaStatus(schema: schema, origin: SchemaOrigin.builtIn),
        hasVault: false,
      );
      expect(find.textContaining('尚未選擇旅途資料夾'), findsOneWidget);
    });
  });

  group('設定頁', () {
    testWidgets('缺檔時顯示建立按鈕，點了之後在資料夾建立 schema.yml 並改為採用它', (tester) async {
      // ListView 只建構看得到的項目：把視窗拉高，讓 schema 區塊在畫面內
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 2400);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncVaultOverride,
            settingsProvider.overrideWith(() => FakeSettings(vault.path)),
            builtInSchemaSourceProvider.overrideWith(
              (ref) async => _read(_builtInPath),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: testLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: testLocale,

            builder: legacyMaterialBridge,
            home: SettingsScreen(),
          ),
        ),
      );
      await settle(tester);
      expect(find.text('旅途 schema'), findsOneWidget);
      expect(find.textContaining('沒有 schema.yml'), findsOneWidget);

      await tester.tap(find.text('在資料夾建立 schema.yml'));
      await settle(tester);

      expect(schemaFile().existsSync(), isTrue);
      expect(find.textContaining('使用旅途資料夾內的 schema.yml'), findsOneWidget);
      expect(find.text('在資料夾建立 schema.yml'), findsNothing);
    });

    testWidgets('舊的 schema.yml 缺公休：預覽後加入，先備份、只新增、之後不再提示', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 2400);
      addTearDown(tester.view.reset);
      final old = _read(_builtInPath)
          .replaceFirst('      closed_days: 公休\n', '')
          .replaceFirst(
            RegExp(r'      # 公休日：[\s\S]*?        type: text\n'),
            '',
          );
      schemaFile().writeAsStringSync(old);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncVaultOverride,
            settingsProvider.overrideWith(() => FakeSettings(vault.path)),
            builtInSchemaSourceProvider.overrideWith(
              (ref) async => _read(_builtInPath),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: testLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: testLocale,

            builder: legacyMaterialBridge,
            home: SettingsScreen(),
          ),
        ),
      );
      await settle(tester);
      expect(find.byKey(const Key('schema-missing-fields')), findsOneWidget);
      expect(find.textContaining('公休'), findsWidgets);

      await tester.tap(find.byKey(const Key('schema-add-missing')));
      await tester.pumpAndSettle();
      expect(schemaFile().readAsStringSync(), old, reason: '確認前不動檔案');
      await tester.tap(find.byKey(const Key('schema-add-missing-confirm')));
      await settle(tester);

      final text = schemaFile().readAsStringSync();
      expect(text, contains('closed_days: 公休'));
      expect(text, contains('label: 公休'));
      for (final line in old.split('\n')) {
        expect(text, contains(line));
      }
      final backups = Directory(
        p.join(vault.path, '.vault_trip', 'backups'),
      ).listSync(recursive: true).whereType<File>();
      expect(backups.any((f) => f.readAsStringSync() == old), isTrue);
      expect(find.byKey(const Key('schema-missing-fields')), findsNothing);
    });
  });
}

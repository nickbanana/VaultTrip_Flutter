import 'package:vault_trip/l10n/app_localizations.dart';
import '../support/l10n.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

import '../support/sync_vault.dart';
import '../support/fakes.dart';

ItineraryNote itineraryOf(String content, [String path = 'trip.md']) =>
    SchemaParser(builtInSchema).parse(filePath: path, content: content)
        as ItineraryNote;

class _Settings extends SettingsNotifier {
  final String path;
  _Settings(this.path);
  @override
  Future<SettingsState> build() async => SettingsState(vaultPath: path);
  @override
  Future<bool> selectAndSaveVaultPath() async => true;
}

/// 可以指定哪些操作失敗、或讓寫入停在半路的儲存
class FaultyStorage extends SyncVaultStorage {
  FaultyStorage(super.rootPath);
  bool failWrite = false, failList = false, failIsDirectory = false;
  String? failRead;
  Completer<void>? writeGate;

  Never _fail(String path) => throw VaultStorageException(path, '測試用的失敗');

  @override
  Future<void> writeString(String path, String content) async {
    if (failWrite) _fail(path);
    await super.writeString(path, content);
    await writeGate?.future;
  }

  @override
  Future<bool> createIfMissing(String path, String content) async {
    if (failWrite) _fail(path);
    return super.createIfMissing(path, content);
  }

  @override
  Future<bool> isDirectory(String path) async {
    if (failIsDirectory) _fail(path);
    return super.isDirectory(path);
  }

  @override
  Future<List<VaultEntry>> list(String directory) async {
    if (failList) _fail(directory);
    return super.list(directory);
  }

  @override
  Future<String> readString(String path) async {
    if (path == failRead) _fail(path);
    return super.readString(path);
  }
}

class Vault {
  final Directory dir;
  final FaultyStorage storage;
  Vault._(this.dir) : storage = FaultyStorage(dir.path);

  factory Vault.create() {
    final dir = Directory.systemTemp.createTempSync('vault_trip_regression');
    addTearDown(() => dir.deleteSync(recursive: true));
    return Vault._(dir);
  }

  File file(String name) => File('${dir.path}/$name');
  void write(String name, String text) => file(name)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);
  String read(String name) => file(name).readAsStringSync();

  List<Override> get overrides => [
    settingsProvider.overrideWith(() => _Settings(dir.path)),
    builtInSchemaSourceProvider.overrideWith(
      (ref) async => builtInSchemaSource,
    ),
    vaultStorageProvider.overrideWith((ref) async => storage),
  ];

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    List<Override> extra = const [],
    Size size = const Size(900, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...overrides, ...extra],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: testLocale,
          builder: legacyMaterialBridge,
          home: home,
        ),
      ),
    );
    await settle(tester);
  }
}

ProviderContainer containerOf(WidgetTester tester, Type screen) =>
    ProviderScope.containerOf(tester.element(find.byType(screen)));

/// 放一個按鈕，按下去執行 [action]
Widget launcher(void Function(BuildContext context, WidgetRef ref) action) =>
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => action(context, ref),
          child: const Text('go'),
        ),
      ),
    );

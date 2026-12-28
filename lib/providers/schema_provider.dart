import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/schema/schema_field_additions.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart'
    as schema_editor;
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/storage/migration_backup.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/l10n/active_l10n.dart';

const String builtInSchemaAsset = 'assets/schemas/trip_schema_v1.yml';

/// 旅途資料夾根目錄裡的 schema 檔名
const String schemaFileName = 'schema.yml';

/// 目前使用的 schema 來自哪裡
enum SchemaOrigin {
  /// 旅途資料夾裡的 schema.yml
  folder,

  /// App 內建（資料夾沒有、格式有誤，或尚未選擇資料夾）
  builtIn,
}

class SchemaStatus {
  final VaultSchema schema;
  final SchemaOrigin origin;

  /// 已選了資料夾，但裡面沒有 schema.yml
  final bool fileMissing;

  /// schema.yml 存在但無法使用的原因（此時改用內建 schema）
  final String? error;

  const SchemaStatus({
    required this.schema,
    required this.origin,
    this.fileMissing = false,
    this.error,
  });
}

/// 內建 schema 的原始文字（測試時可以覆寫）
final builtInSchemaSourceProvider = FutureProvider<String>(
  (ref) => rootBundle.loadString(builtInSchemaAsset),
);

/// 決定 App 這次使用哪一份 schema：
/// 旅途資料夾的 schema.yml 優先；沒有或有誤時退回內建 schema。
/// 這裡只讀不寫，絕不動使用者的檔案。
final schemaStatusProvider = FutureProvider<SchemaStatus>((ref) async {
  final settings = await ref.watch(settingsProvider.future);
  final builtInSource = await ref.watch(builtInSchemaSourceProvider.future);
  final loader = SchemaLoader();
  // 內建檔案若有誤是程式錯誤，直接丟出
  final builtIn = loader.parse(builtInSource);

  final vaultPath = settings.vaultPath;
  if (vaultPath == null || vaultPath.isEmpty) {
    return SchemaStatus(schema: builtIn, origin: SchemaOrigin.builtIn);
  }

  final String? text;
  try {
    final storage = await ref.watch(vaultStorageProvider.future);
    text = await storage.readStringIfExists(schemaFileName);
  } on VaultStorageException catch (e) {
    return SchemaStatus(
      schema: builtIn,
      origin: SchemaOrigin.builtIn,
      error: '無法讀取 schema.yml：${e.message}',
    );
  }
  if (text == null) {
    return SchemaStatus(
      schema: builtIn,
      origin: SchemaOrigin.builtIn,
      fileMissing: true,
    );
  }

  try {
    return SchemaStatus(
      schema: loader.parse(text),
      origin: SchemaOrigin.folder,
    );
  } on FormatException catch (e) {
    return SchemaStatus(
      schema: builtIn,
      origin: SchemaOrigin.builtIn,
      error: e.message,
    );
  }
});

/// 使用者主動要求時，才在旅途資料夾建立 schema.yml
class SchemaActions {
  final Ref _ref;
  const SchemaActions(this._ref);

  /// 回傳 true 表示已建立；false 表示資料夾裡已有 schema.yml，未覆蓋。
  Future<bool> createFolderSchema() async {
    final settings = await _ref.read(settingsProvider.future);
    final vaultPath = settings.vaultPath;
    if (vaultPath == null || vaultPath.isEmpty) {
      throw StateError('尚未選擇旅途資料夾');
    }
    final source = await _ref.read(builtInSchemaSourceProvider.future);
    final storage = await _ref.read(vaultStorageProvider.future);
    final created = await storage.createIfMissing(schemaFileName, source);
    _ref.invalidate(schemaStatusProvider);
    return created;
  }

  /// 對旅途資料夾的 schema.yml 套用 [transform]：先試算（出錯就什麼都不改）、
  /// 備份原檔到隱藏資料夾、再寫入（有修改時間與大小檢查），最後重新載入 schema。
  /// 結果和原文一樣時什麼都不做，回傳 null；否則回傳備份資料夾的路徑。
  /// 無法套用時丟 [SchemaPatchException]。
  Future<String?> editSchemaText(String Function(String text) transform) async {
    final storage = await _ref.read(vaultStorageProvider.future);
    final text = await storage.readStringIfExists(schemaFileName);
    if (text == null) throw SchemaPatchException(activeL10n.errNoSchemaFile);
    if (transform(text) == text) return null; // 先確認能改、有變動，才備份
    final backup = await backupFiles(storage, [schemaFileName]);
    await editTextFile(
      storage: storage,
      path: schemaFileName,
      transform: transform,
    );
    _ref.invalidate(schemaStatusProvider);
    return backup;
  }

  /// 在 schema.yml 加入待辦區塊（只插入需要的幾行，註解與排版不動）。
  /// 回傳備份資料夾的路徑。
  Future<String> enableTodos() async =>
      (await editSchemaText(enableTodoSectionInSchemaText))!;

  /// 改行程筆記或景點清單第 [index] 個區塊的標題。回傳備份資料夾的路徑；沒有變動回傳 null。
  /// [from] 是畫面上的舊標題：檔案裡那個位置已經不是它（被其他程式改過）就不改。
  /// 只改 schema.yml；既有筆記裡的標題要另外遷移（見 `SchemaMigrationActions`）。
  Future<String?> renameSection({
    required SchemaNoteKind note,
    required int index,
    required String from,
    required String heading,
  }) => editSchemaText((text) {
    _expectAt(
      text,
      index,
      from,
      (schema) => [
        for (final s in noteSchemaOf(schema, note).sections) s.heading,
      ],
    );
    return schema_editor.renameSectionHeading(
      text,
      note: switch (note) {
        SchemaNoteKind.itinerary => 'itinerary',
        SchemaNoteKind.placeList => 'place_list',
      },
      index: index,
      heading: heading,
    );
  });

  /// 檔案裡第 [index] 個名稱要是 [expected]，否則丟 [SchemaPatchException]
  void _expectAt(
    String text,
    int index,
    String expected,
    List<String> Function(VaultSchema schema) namesOf,
  ) {
    final List<String> names;
    try {
      names = namesOf(SchemaLoader().parse(text));
    } on FormatException catch (e) {
      throw SchemaPatchException(activeL10n.errSchemaLoadFailed(e.message));
    }
    if (index >= names.length || names[index] != expected) {
      throw SchemaPatchException(activeL10n.errSchemaChangedElsewhere);
    }
  }

  /// 改景點項目第 [index] 個欄位的標籤（畫面上原本是 [from]）。回傳備份資料夾的路徑；沒有變動回傳 null。
  Future<String?> renamePlaceFieldLabel(int index, String from, String label) =>
      editSchemaText((text) {
        _expectAt(
          text,
          index,
          from,
          (schema) => [for (final f in schema.placeItem.fields) f.label],
        );
        return schema_editor.renamePlaceFieldLabel(
          text,
          index: index,
          label: label,
        );
      });

  /// 把內建 schema 新增、旅途資料夾的 schema.yml 還沒有的景點欄位補進去（只新增，
  /// 不動其他內容）。回傳備份資料夾的路徑；沒有缺的回傳 null。
  Future<String?> addMissingPlaceFields() async {
    final builtIn = SchemaLoader().parse(
      await _ref.read(builtInSchemaSourceProvider.future),
    );
    return editSchemaText((text) {
      final missing = missingPlaceFields(SchemaLoader().parse(text), builtIn);
      return addPlaceFieldsToSchemaText(text, missing, builtIn);
    });
  }

  /// 設定花費換算的固定匯率。回傳備份資料夾的路徑；沒有變動回傳 null。
  Future<String?> setExpenseRate(double rate) =>
      editSchemaText((text) => schema_editor.setExpenseRate(text, rate));

  /// 設定新筆記放哪個資料夾。回傳備份資料夾的路徑；沒有變動回傳 null。
  Future<String?> setNoteFolder(NoteFolderKind kind, String folder) =>
      editSchemaText((text) => schema_editor.setNoteFolder(text, kind, folder));

  /// 設定單日項目行首時間的分隔符號。回傳備份資料夾的路徑；沒有變動回傳 null。
  Future<String?> setEntryTimeSeparator(String separator) => editSchemaText(
    (text) => schema_editor.setEntryTimeSeparator(text, separator),
  );
}

final schemaActionsProvider = Provider((ref) => SchemaActions(ref));

/// 旅途資料夾的 schema.yml 缺少的內建景點欄位（新版 App 新增的）；用內建 schema
/// 或沒有缺就是空清單
final missingPlaceFieldsProvider = FutureProvider<List<FieldSchema>>((
  ref,
) async {
  final status = await ref.watch(schemaStatusProvider.future);
  if (status.origin != SchemaOrigin.folder) return const [];
  final builtIn = SchemaLoader().parse(
    await ref.watch(builtInSchemaSourceProvider.future),
  );
  return missingPlaceFields(status.schema, builtIn);
});

/// 目前使用的 schema；載入中或失敗時為 null
final activeSchemaProvider = Provider<VaultSchema?>(
  (ref) => ref.watch(schemaStatusProvider).value?.schema,
);

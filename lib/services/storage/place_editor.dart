import 'package:path/path.dart' as p;
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import '../../models/vault_schema.dart';
import '../schema/day_body.dart';
import '../schema/day_patcher.dart';
import '../schema/day_structure.dart';
import '../schema/place_inserter.dart';
import '../schema/place_locator.dart';
import '../schema/place_patcher.dart';
import '../schema/section_patcher.dart';
import '../schema/shopping_list.dart';
import '../schema/todo_list.dart';
import 'vault_storage.dart';

/// 讀取之後、寫入之前，檔案被別的程式（例如同步工具）改過
class VaultEditConflict implements Exception {
  /// 哪個檔案、前後差在哪裡，只給錯誤紀錄看
  final String? detail;
  const VaultEditConflict([this.detail]);

  @override
  String toString() => detail == null ? '檔案剛被修改' : '檔案剛被修改（$detail）';
}

/// 把景點加進 [path] 的 [sectionHeading] 區塊
Future<void> addPlace({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required String sectionHeading,
  required Map<String, String> values,
}) => _editFile(
  storage,
  path,
  (content) => insertPlaceItem(
    content: content,
    schema: schema,
    sectionHeading: sectionHeading,
    values: values,
  ),
);

/// 修改（可同時換區塊）[ref] 指的景點，見 [updatePlace]
Future<void> editPlace({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required PlaceRef ref,
  required Map<String, String> changes,
  String? targetSection,
}) => _editFile(
  storage,
  path,
  (content) => updatePlace(
    content: content,
    schema: schema,
    ref: ref,
    changes: changes,
    targetSection: targetSection,
  ),
);

/// 刪除 [ref] 指的景點
Future<void> removePlace({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required PlaceRef ref,
}) => _editFile(
  storage,
  path,
  (content) => deletePlace(content: content, schema: schema, ref: ref),
);

/// 把 [ref] 指的單日標題之後的內容換成 [body]，見 [updateDayBody]
Future<void> editDayBody({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required DayRef ref,
  required String body,
}) => _editFile(
  storage,
  path,
  (content) =>
      updateDayBody(content: content, schema: schema, ref: ref, body: body),
);

/// 對呼叫當下的最新內容套用 [transform]；
/// 寫入前比對修改時間與大小，不一致就放棄，不覆蓋。內容沒變就不寫。
Future<void> _editFile(
  VaultStorage storage,
  String path,
  String Function(String content) transform,
) async {
  final before = await storage.stat(path);
  if (before == null) {
    throw VaultStorageException(
      path,
      '找不到檔案',
      kind: VaultStorageErrorKind.notFound,
    );
  }
  final content = await storage.readString(path);
  final updated = transform(content);
  if (updated == content) return;
  final after = await storage.stat(path);
  if (after == null ||
      after.modified != before.modified ||
      after.size != before.size) {
    String show(VaultFileStat? s) =>
        s == null ? '不存在' : '${s.modified.toIso8601String()} ${s.size} bytes';
    throw VaultEditConflict('$path：${show(before)} → ${show(after)}');
  }
  await storage.writeString(path, updated);
}

/// 新增 [date] 這一天（只有標題行），見 [insertDay]
Future<void> addDay({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required DateTime date,
}) => _editFile(
  storage,
  path,
  (content) => insertDay(content: content, schema: schema, date: date),
);

/// 刪除 [ref] 指的單日，見 [deleteDay]
Future<void> removeDay({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required DayRef ref,
}) => _editFile(
  storage,
  path,
  (content) => deleteDay(content: content, schema: schema, ref: ref),
);

/// 把 [ref] 指的文字區塊標題之後的內容換成 [body]，見 [updateSectionBody]
Future<void> editSectionBody({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required SectionRef ref,
  required String body,
}) => _editFile(
  storage,
  path,
  (content) =>
      updateSectionBody(content: content, schema: schema, ref: ref, body: body),
);

/// 改待辦區塊的內容，見 [updateTodoSection]；[create] 為 true 時區塊不存在就新增
Future<void> editTodos({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required DayBody Function(DayBody body) change,
  bool create = false,
}) => _editFile(
  storage,
  path,
  (content) => updateTodoSection(
    content: content,
    schema: schema,
    change: change,
    create: create,
  ),
);

/// 對 [path] 的最新內容套用 [transform]（有修改時間與大小檢查），給 schema.yml 這類單檔修改用
Future<void> editTextFile({
  required VaultStorage storage,
  required String path,
  required String Function(String content) transform,
}) => _editFile(storage, path, transform);

/// 改代購區塊的內容，見 [updateShoppingSection]
Future<void> editShopping({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required DayBody Function(DayBody body) change,
}) => _editFile(
  storage,
  path,
  (content) =>
      updateShoppingSection(content: content, schema: schema, change: change),
);

/// 把 [name] 加進委託人名單 [path]（`委託人.md`）；檔案不存在就建立，已經在名單裡就不動
Future<void> addClientToRoster({
  required VaultStorage storage,
  required String path,
  required String name,
}) async {
  final existing = await storage.readStringIfExists(path);
  if (existing == null) {
    await storage.createIfMissing(path, rosterWithClient(null, name));
    return;
  }
  await _editFile(storage, path, (content) => rosterWithClient(content, name));
}

/// 建立獨立的代購清單筆記（只有標題與代購區塊標題），回傳它的路徑。
/// 預設檔名已被別的筆記用掉時，依序試 `代購清單2.md`、`代購清單3.md`…
Future<String> createShoppingNote({
  required VaultStorage storage,
  required VaultSchema schema,
}) async {
  final content = newShoppingNoteContent(schema);
  final stem = p.withoutExtension(defaultShoppingNotePath);
  for (var n = 1; n < 100; n++) {
    final path = n == 1 ? defaultShoppingNotePath : '$stem$n.md';
    if (await storage.createIfMissing(path, content)) return path;
  }
  throw StateError('無法建立代購清單筆記');
}

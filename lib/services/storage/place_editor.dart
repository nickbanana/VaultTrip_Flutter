import '../../models/vault_schema.dart';
import '../schema/place_inserter.dart';
import 'vault_storage.dart';

/// 讀取之後、寫入之前，檔案被別的程式（例如同步工具）改過
class VaultEditConflict implements Exception {
  const VaultEditConflict();

  @override
  String toString() => '檔案剛被修改';
}

/// 把景點加進 [path] 的 [sectionHeading] 區塊。
///
/// 插入到呼叫當下的最新內容；寫入前比對修改時間與大小，不一致就放棄，不覆蓋。
Future<void> addPlace({
  required VaultStorage storage,
  required String path,
  required VaultSchema schema,
  required String sectionHeading,
  required Map<String, String> values,
}) async {
  final before = await storage.stat(path);
  if (before == null) {
    throw VaultStorageException(
      path,
      '找不到檔案',
      kind: VaultStorageErrorKind.notFound,
    );
  }
  final updated = insertPlaceItem(
    content: await storage.readString(path),
    schema: schema,
    sectionHeading: sectionHeading,
    values: values,
  );
  final after = await storage.stat(path);
  if (after == null ||
      after.modified != before.modified ||
      after.size != before.size) {
    throw const VaultEditConflict();
  }
  await storage.writeString(path, updated);
}

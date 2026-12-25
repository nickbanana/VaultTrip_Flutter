import '../../models/vault_schema.dart';
import '../itinerary/reschedule.dart';
import '../schema/day_patcher.dart';
import 'migration_backup.dart';
import 'place_editor.dart';
import 'vault_storage.dart';

/// 目標已寫入、來源沒刪成功：現在兩邊都有
class SourceNotRemovedException implements Exception {
  final Object cause;

  const SourceNotRemovedException(this.cause);

  @override
  String toString() => '目標已寫入，但原本的那一份沒拿掉：$cause';
}

/// 跨檔案共用的骨架：備份 [backup] → [writeTarget] → 從 [sourcePath] 刪除。
///
/// 寫目標失敗就直接拋出，不動來源；目標成功但刪除來源失敗時改丟 [SourceNotRemovedException]。
Future<void> writeThenRemove({
  required VaultStorage storage,
  required List<String> backup,
  required Future<void> Function() writeTarget,
  required String sourcePath,
  required String Function(String) removeFromSource,
}) async {
  await backupFiles(storage, backup);
  await writeTarget();
  try {
    await editTextFile(
      storage: storage,
      path: sourcePath,
      transform: removeFromSource,
    );
  } catch (e) {
    throw SourceNotRemovedException(e);
  }
}

/// 把一個行程項目移到別天。
///
/// 同一個檔案一次寫完、不備份；不同檔案先讀最新內容試算兩邊，都成功才備份、先寫目標、再刪來源。
Future<void> moveUnitToDay({
  required VaultStorage storage,
  required VaultSchema schema,
  required String sourcePath,
  required UnitRef source,
  required String targetPath,
  required DayRef target,
  required DateTime targetDate,
  required bool keepTime,
}) async {
  if (sourcePath == targetPath) {
    await editTextFile(
      storage: storage,
      path: sourcePath,
      transform: (content) => moveUnitInFile(
        content: content,
        schema: schema,
        source: source,
        target: target,
        targetDate: targetDate,
        keepTime: keepTime,
      ),
    );
    return;
  }

  final departureTo = keepTime ? targetDate : null;
  final sourceContent = await storage.readString(sourcePath);
  final targetContent = await storage.readString(targetPath);
  final preview = takeUnit(
    content: sourceContent,
    schema: schema,
    source: source,
    keepTime: keepTime,
    departureTo: departureTo,
  );
  putUnit(
    content: targetContent,
    schema: schema,
    day: target,
    unit: preview.unit,
  );

  await writeThenRemove(
    storage: storage,
    backup: [sourcePath, targetPath],
    writeTarget: () => editTextFile(
      storage: storage,
      path: targetPath,
      transform: (content) => putUnit(
        content: content,
        schema: schema,
        day: target,
        unit: preview.unit,
      ),
    ),
    sourcePath: sourcePath,
    removeFromSource: (content) => takeUnit(
      content: content,
      schema: schema,
      source: source,
      keepTime: keepTime,
      departureTo: departureTo,
    ).content,
  );
}

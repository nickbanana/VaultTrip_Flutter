import '../../models/vault_schema.dart';
import '../itinerary/reschedule.dart';
import '../itinerary/wishlist_return.dart';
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

/// 要退回的既有待選檔案已經不在（例如在電腦上刪除或改名後同步過來）
class WishlistFileMissingException implements Exception {
  const WishlistFileMissingException();

  @override
  String toString() => '待選檔案已經不在了，請下拉重新整理再試';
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

/// 有幾個檔案已經改好，後面的沒改成
class PartlyDroppedException implements Exception {
  /// 已經改好的檔案
  final Set<String> done;
  final Object cause;

  const PartlyDroppedException(this.done, this.cause);

  @override
  String toString() => '只改好一部分：$cause';
}

/// 「就選這天」：從每個檔案（[drops] 的 key）拿掉別天的項目，留下 [keep] 那天的。
///
/// 先全部試算，都可以才備份、逐一寫入。每次寫入前都確認 [keep] 那天還是原樣，
/// 免得它剛在別處被刪掉，結果每一天都沒有。第一個檔案就失敗時直接拋出（什麼都沒改），
/// 之後才失敗丟 [PartlyDroppedException]。
Future<void> dropUnits({
  required VaultStorage storage,
  required VaultSchema schema,
  required String keepPath,
  required DayRef keep,
  required Map<String, List<UnitRef>> drops,
}) async {
  Future<void> checkKeep() async {
    if (resolveDay(await storage.readString(keepPath), schema, keep) == null) {
      throw const DayNotFoundException();
    }
  }

  await checkKeep();
  for (final MapEntry(key: path, value: units) in drops.entries) {
    dropUnitsInFile(
      content: await storage.readString(path),
      schema: schema,
      units: units,
    );
  }
  await backupFiles(storage, [...drops.keys]);

  final done = <String>{};
  for (final MapEntry(key: path, value: units) in drops.entries) {
    try {
      await checkKeep();
      await editTextFile(
        storage: storage,
        path: path,
        transform: (content) =>
            dropUnitsInFile(content: content, schema: schema, units: units),
      );
      done.add(path);
    } catch (e) {
      if (done.isEmpty) rethrow;
      throw PartlyDroppedException(done, e);
    }
  }
}

/// 把一個行程項目退回待選行程；回傳實際寫入（或對應）的待選檔案路徑。
///
/// 先對來源試算 [takeUnit] 確認項目還在，再走 [writeThenRemove]：
/// - [existingPath] 非 null：[details] 非空時補到原檔最後，空的不改原檔。
/// - [existingPath] 為 null：在 [folder] 下用 `createIfMissing` 建 `<stem>.md`（同名改試 `2`–`99`）。
/// 出門提醒一律刪除。既有檔案不在時丟 [WishlistFileMissingException]，什麼都不改。
Future<String> returnUnitToWishlist({
  required VaultStorage storage,
  required VaultSchema schema,
  required String sourcePath,
  required UnitRef source,
  required String? existingPath,
  required List<String> details,
  required String folder,
  required String stem,
  required String newContent,
}) async {
  final sourceContent = await storage.readString(sourcePath);
  takeUnit(
    content: sourceContent,
    schema: schema,
    source: source,
    departureTo: null,
  );

  Future<void> checkExisting() async {
    if (existingPath != null && await storage.stat(existingPath) == null) {
      throw const WishlistFileMissingException();
    }
  }

  await checkExisting();
  String? targetPath = existingPath;
  final backup = [
    sourcePath,
    if (existingPath != null && details.isNotEmpty) existingPath,
  ];
  await writeThenRemove(
    storage: storage,
    backup: backup,
    writeTarget: () async {
      if (existingPath != null) {
        // 沒有要補的也要確認檔案還在，否則從當天刪掉之後就哪裡都沒有了
        await checkExisting();
        if (details.isEmpty) return;
        await editTextFile(
          storage: storage,
          path: existingPath,
          transform: (content) =>
              appendReturnDetails(content, date: source.date, details: details),
        );
        return;
      }
      final prefix = folder.isEmpty
          ? ''
          : (folder.endsWith('/') ? folder : '$folder/');
      for (var n = 1; n < 100; n++) {
        final candidate = n == 1 ? '$prefix$stem.md' : '$prefix$stem$n.md';
        if (await storage.createIfMissing(candidate, newContent)) {
          targetPath = candidate;
          return;
        }
      }
      throw StateError('無法建立待選行程檔案');
    },
    sourcePath: sourcePath,
    removeFromSource: (content) => takeUnit(
      content: content,
      schema: schema,
      source: source,
      departureTo: null,
    ).content,
  );
  return targetPath!;
}

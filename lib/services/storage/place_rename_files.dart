import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../itinerary/place_rename.dart';
import '../schema/place_inserter.dart';
import '../schema/place_locator.dart';
import '../schema/place_patcher.dart';
import '../wikilink/wikilink_resolver.dart';
import 'migration_backup.dart';
import 'place_editor.dart';
import 'vault_storage.dart';

/// 確認之後、套用之前，連結的數量和預覽時不一樣（被其他程式改過）
class PlaceRenameChangedException implements Exception {
  const PlaceRenameChangedException();

  @override
  String toString() => '筆記內容已變更（可能被其他程式改過），請再試一次';
}

/// 景點改名，連同要一起改的連結
class PlaceRenamePlan {
  /// 景點清單的路徑
  final String path;
  final PlaceRef ref;
  final Map<String, String> changes;
  final String? targetSection;
  final String oldName, newName;
  final VaultLinkIndex index;

  /// 有連結要改的筆記（路徑 → 連結數），可能包含景點清單自己
  final Map<String, int> counts;

  const PlaceRenamePlan({
    required this.path,
    required this.ref,
    required this.changes,
    required this.targetSection,
    required this.oldName,
    required this.newName,
    required this.index,
    required this.counts,
  });

  int get files => counts.length;
  int get links => counts.values.fold(0, (sum, n) => sum + n);

  ({String content, int count}) _rewrite(String source, String content) =>
      rewritePlaceLinks(
        content,
        sourcePath: source,
        index: index,
        listPath: path,
        oldName: oldName,
        newName: newName,
      );

  /// 景點清單的新內容：改景點，再改清單自己裡面的連結
  ({String content, int count}) _editList(String content, VaultSchema schema) =>
      _rewrite(
        path,
        updatePlace(
          content: content,
          schema: schema,
          ref: ref,
          changes: changes,
          targetSection: targetSection,
        ),
      );
}

/// 預覽 [changes] 會不會改掉景點名稱、要跟著改哪些連結；什麼都不寫。
///
/// 名稱沒變、沒有連結指到它（包含同名景點的第二個以後，連結指的是第一個）時回傳 null，
/// 照一般的修改存檔就好。欄位不合規則，或新名稱和清單裡別的景點分不出來時，
/// 丟 [PlaceInsertException]。
Future<PlaceRenamePlan?> planPlaceRename({
  required VaultStorage storage,
  required VaultSchema schema,
  required String path,
  required PlaceRef ref,
  required Map<String, String> changes,
  String? targetSection,
}) async {
  final nameKey = schema.placeItem.roles[ItemRole.name]?.firstOrNull;
  final newName = changes[nameKey]?.trim();
  if (nameKey == null || newName == null) return null;

  final content = await storage.readString(path);
  final block = resolvePlace(content, schema, ref);
  if (block == null) throw const PlaceNotFoundException();
  String nameOf(PlaceBlock b) => '${b.data[nameKey] ?? ''}'.trim();
  final oldName = nameOf(block);
  if (oldName.isEmpty || oldName == newName) return null;

  final blocks = findPlaceBlocks(content, schema);
  final linked = blocks.firstWhere((b) => headingMatches(nameOf(b), oldName));
  if (linked.start != block.start) return null;

  final entries = await storage.listFilesRecursive('', false);
  PlaceRenamePlan planOf(Map<String, int> counts) => PlaceRenamePlan(
    path: path,
    ref: ref,
    changes: changes,
    targetSection: targetSection,
    oldName: oldName,
    newName: newName,
    index: VaultLinkIndex(filePaths: [for (final e in entries) e.path]),
    counts: counts,
  );
  final draft = planOf(const {});
  final counts = <String, int>{};
  final own = draft._editList(content, schema).count;
  if (own > 0) counts[path] = own;
  for (final entry in entries) {
    if (entry.path == path || !entry.path.toLowerCase().endsWith('.md')) {
      continue;
    }
    // 列出之後才被刪掉的略過
    final text = await storage.readStringIfExists(entry.path);
    if (text == null) continue;
    final count = draft._rewrite(entry.path, text).count;
    if (count > 0) counts[entry.path] = count;
  }
  if (counts.isEmpty) return null;
  final taken = blocks.any(
    (b) => b.start != block.start && headingMatches(nameOf(b), newName),
  );
  if (taken) {
    throw PlaceInsertException(activeL10n.errPlaceRenameTaken(newName));
  }
  return planOf(counts);
}

/// 套用 [plan]：先重新試算（和預覽不同就丟 [PlaceRenameChangedException]，什麼都不改），
/// 再備份全部原檔，先寫景點清單、再逐份改連結。景點清單寫不進去時直接拋出，其他筆記不動；
/// 之後某一份失敗不影響其他份，回傳沒改成的路徑。
Future<Set<String>> applyPlaceRename({
  required VaultStorage storage,
  required VaultSchema schema,
  required PlaceRenamePlan plan,
}) async {
  String checked(String path, ({String content, int count}) result) {
    if (result.count != (plan.counts[path] ?? 0)) {
      throw const PlaceRenameChangedException();
    }
    return result.content;
  }

  String editList(String content) =>
      checked(plan.path, plan._editList(content, schema));
  String editLinks(String path, String content) =>
      checked(path, plan._rewrite(path, content));

  final others = [
    for (final path in plan.counts.keys)
      if (path != plan.path) path,
  ];
  editList(await storage.readString(plan.path));
  for (final path in others) {
    editLinks(path, await storage.readString(path));
  }
  await backupFiles(storage, [plan.path, ...others]);

  await editTextFile(storage: storage, path: plan.path, transform: editList);
  final failed = <String>{};
  for (final path in others) {
    try {
      await editTextFile(
        storage: storage,
        path: path,
        transform: (content) => editLinks(path, content),
      );
    } catch (e) {
      recordError(e);
      failed.add(path);
    }
  }
  return failed;
}

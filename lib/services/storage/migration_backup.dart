import 'vault_storage.dart';

/// 旅途資料夾裡放遷移前備份的隱藏資料夾（`.` 開頭，不會被當成筆記掃描，Obsidian 預設也不顯示）
const String backupRoot = '.vault_trip/backups';

String _two(int n) => n.toString().padLeft(2, '0');

/// 備份資料夾名稱用的時間：`20261225-153000`
String backupStamp(DateTime t) =>
    '${t.year}${_two(t.month)}${_two(t.day)}-'
    '${_two(t.hour)}${_two(t.minute)}${_two(t.second)}';

/// 批次修改使用者的檔案之前，先把 [paths] 的原檔複製到 `.vault_trip/backups/<時間>/`
/// （保留原本的相對路徑）。不存在的檔案略過；回傳備份資料夾的路徑。
/// 絕不覆蓋既有備份：同一秒重複備份會換成 `<時間>-2`。
Future<String> backupFiles(
  VaultStorage storage,
  List<String> paths, {
  DateTime? now,
}) async {
  final stamp = backupStamp(now ?? DateTime.now());
  final contents = <String, String>{};
  for (final path in paths) {
    final content = await storage.readStringIfExists(path);
    if (content != null) contents[path] = content;
  }
  for (var attempt = 1; ; attempt++) {
    final folder = '$backupRoot/${attempt == 1 ? stamp : '$stamp-$attempt'}';
    var created = true;
    for (final entry in contents.entries) {
      final ok = await storage.createIfMissing(
        '$folder/${entry.key}',
        entry.value,
      );
      if (!ok) {
        created = false;
        break;
      }
    }
    if (created) return folder;
  }
}

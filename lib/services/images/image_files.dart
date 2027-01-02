import 'dart:typed_data';

import '../itinerary/wishlist_return.dart' show safeFileStem;
import '../storage/migration_backup.dart' show backupStamp;
import '../storage/vault_storage.dart';

/// 代購參考圖片放的資料夾
const String shoppingImageFolder = '附件/代購';

/// 把 [images]（JPEG）依序寫進 [folder]，回傳各自的路徑，給 `![[…]]` 用。
/// 檔名是 [name] 加時間：兩台裝置各自離線新增時，流水號會撞名，時間不會。
/// 同名就加數字，絕不覆蓋。任一張失敗就丟例外，已寫好的留著。
/// 資料夾裡會放一個 `.nomedia`，手機相簿才不會多出這些副本。
Future<List<String>> saveImages({
  required VaultStorage storage,
  required String folder,
  required String name,
  required List<Uint8List> images,
  required DateTime now,
}) async {
  final base = '$folder/${safeFileStem(name)}-${backupStamp(now)}';
  final paths = <String>[];
  // 先放再寫圖，圖片才不會先被相簿掃到
  try {
    await storage.createBytesIfMissing('$folder/.nomedia', Uint8List(0));
  } on Exception {
    // 放不進去只是相簿會多出圖片，不影響存圖
  }
  var n = 1;
  for (final image in images) {
    while (true) {
      final path = n == 1 ? '$base.jpg' : '$base-$n.jpg';
      n++;
      if (await storage.createBytesIfMissing(path, image)) {
        paths.add(path);
        break;
      }
    }
  }
  return paths;
}

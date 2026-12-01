import 'dart:io';

import 'package:path/path.dart' as p;

/// 讀寫旅途資料夾根目錄的 `schema.yml`。
///
/// 寫入只有 [createIfMissing] 一種，而且絕不覆蓋既有的檔案。
class SchemaFileService {
  const SchemaFileService();

  static const String fileName = 'schema.yml';

  File fileFor(String vaultPath) => File(p.join(vaultPath, fileName));

  /// 讀取內容；檔案不存在時回傳 null
  Future<String?> read(String vaultPath) async {
    final file = fileFor(vaultPath);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  /// 檔案不存在時才建立並寫入 [content]。已存在則什麼都不做並回傳 false。
  Future<bool> createIfMissing(String vaultPath, String content) async {
    final file = fileFor(vaultPath);
    try {
      await file.create(exclusive: true);
    } on PathExistsException {
      return false;
    }
    await file.writeAsString(content, flush: true);
    return true;
  }
}

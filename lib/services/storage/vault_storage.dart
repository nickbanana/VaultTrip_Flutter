import 'dart:typed_data';

/// 旅途資料夾裡的一個項目（檔案或資料夾）
class VaultEntry {
  /// 相對於旅途資料夾根目錄的路徑，以 `/` 分隔
  final String path;
  final bool isDirectory;

  /// 修改時間（毫秒）與大小：只有 [VaultStorage.listFilesRecursive] 會填，
  /// 列目錄時順便取得，不必再逐檔查詢；拿不到時是 null。不參與相等比較。
  final int? modifiedMs;
  final int? size;

  const VaultEntry({
    required this.path,
    required this.isDirectory,
    this.modifiedMs,
    this.size,
  });

  /// 最後一段名稱
  String get name =>
      path.contains('/') ? path.substring(path.lastIndexOf('/') + 1) : path;

  /// 名稱以 `.` 開頭（隱藏檔或隱藏資料夾）
  bool get isHidden => name.startsWith('.');

  @override
  bool operator ==(Object other) =>
      other is VaultEntry &&
      other.path == path &&
      other.isDirectory == isDirectory;

  @override
  int get hashCode => Object.hash(path, isDirectory);

  @override
  String toString() => 'VaultEntry($path${isDirectory ? '/' : ''})';
}

/// 檔案的基本資訊（用於寫入前比對是否被同步工具改過）
class VaultFileStat {
  final DateTime modified;
  final int size;

  const VaultFileStat({required this.modified, required this.size});
}

enum VaultStorageErrorKind {
  /// 找不到檔案或資料夾
  notFound,

  /// 其他讀寫失敗（權限、磁碟空間…）
  io,
}

class VaultStorageException implements Exception {
  final String path;
  final String message;
  final VaultStorageErrorKind kind;

  const VaultStorageException(
    this.path,
    this.message, {
    this.kind = VaultStorageErrorKind.io,
  });

  bool get isNotFound => kind == VaultStorageErrorKind.notFound;

  @override
  String toString() => 'VaultStorageException($path): $message';
}

/// 檢查並整理旅途資料夾內的相對路徑。
///
/// 路徑以 `/` 分隔，空字串代表根目錄；不可是絕對路徑，也不可包含
/// `.`、`..`、空的片段或反斜線，避免跳出旅途資料夾。
String normalizeVaultPath(String path) {
  if (path.isEmpty) return '';
  if (path.contains('\\') || path.contains('\u0000')) {
    throw ArgumentError.value(path, 'path', '路徑不可包含反斜線或空字元');
  }
  final trimmed = path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;
  final segments = trimmed.split('/');
  for (final segment in segments) {
    if (segment.isEmpty || segment == '.' || segment == '..') {
      throw ArgumentError.value(path, 'path', '必須是相對於旅途資料夾的路徑');
    }
  }
  return segments.join('/');
}

/// 旅途資料夾的檔案存取。
///
/// 所有路徑都是**相對於旅途資料夾根目錄**、以 `/` 分隔的字串（根目錄是空字串），
/// 上層不持有絕對路徑。這讓同一套上層程式碼可以搭配不同的儲存實作
/// （一般檔案系統、Android 的 SAF…）。
abstract class VaultStorage {
  /// 檔案或資料夾是否存在
  Future<bool> exists(String path);

  Future<bool> isDirectory(String path);

  /// 列出 [directory] 的直接子項目（含隱藏項目，順序不保證）。
  /// 資料夾不存在時回傳空清單。
  Future<List<VaultEntry>> list(String directory);

  /// 遞迴列出 [directory] 底下所有**檔案**（不跟隨符號連結，順序不保證）。
  /// [includeHidden] 為 false 時，隱藏的檔案與資料夾（例如 Syncthing 的 `.stversions`）
  /// 連同底下的內容都不列出。資料夾不存在時回傳空清單。
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]);

  /// 讀取文字檔。檔案不存在時丟出 [VaultStorageException]（`isNotFound`）。
  Future<String> readString(String path);

  /// 讀取原始位元組（圖片）。檔案不存在時丟出 [VaultStorageException]（`isNotFound`）。
  Future<Uint8List> readBytes(String path);

  /// 檔案不存在時才建立並寫入 [content]，回傳 true；
  /// 已存在則什麼都不做並回傳 false，**絕不覆蓋**。會一併建立缺少的上層資料夾。
  Future<bool> createIfMissing(String path, String content);

  /// 同 [createIfMissing]，內容是位元組（圖片）。已存在回傳 false，**絕不覆蓋**。
  Future<bool> createBytesIfMissing(String path, Uint8List bytes);

  /// 以原子方式寫入（寫到暫存檔再取代），避免同步工具抓到寫到一半的檔案。
  /// 會一併建立缺少的上層資料夾。
  Future<void> writeString(String path, String content);

  /// 檔案的修改時間與大小；不存在時回傳 null。
  Future<VaultFileStat?> stat(String path);
}

/// 尚未選擇旅途資料夾時使用：沒有任何內容，也不能寫入。
class NoVaultStorage implements VaultStorage {
  const NoVaultStorage();

  VaultStorageException _notFound(String path) => VaultStorageException(
    path,
    '尚未選擇旅途資料夾',
    kind: VaultStorageErrorKind.notFound,
  );

  @override
  Future<bool> exists(String path) async => false;

  @override
  Future<bool> isDirectory(String path) async => false;

  @override
  Future<List<VaultEntry>> list(String directory) async => const [];

  @override
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]) async => const [];

  @override
  Future<String> readString(String path) => Future.error(_notFound(path));

  @override
  Future<Uint8List> readBytes(String path) => Future.error(_notFound(path));

  @override
  Future<bool> createIfMissing(String path, String content) =>
      Future.error(_notFound(path));

  @override
  Future<bool> createBytesIfMissing(String path, Uint8List bytes) =>
      Future.error(_notFound(path));

  @override
  Future<void> writeString(String path, String content) =>
      Future.error(_notFound(path));

  @override
  Future<VaultFileStat?> stat(String path) async => null;
}

extension ReadIfExists on VaultStorage {
  /// 讀取文字檔；檔案不存在時回傳 null。
  Future<String?> readStringIfExists(String path) async {
    try {
      return await readString(path);
    } on VaultStorageException catch (e) {
      if (e.isNotFound) return null;
      rethrow;
    }
  }
}

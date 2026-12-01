/// 旅途資料夾的位置字串（存在設定裡）有兩種：
/// - Android SAF：`content://…/tree/…` 開頭的 tree URI
/// - 一般檔案系統路徑（桌面開發用）
bool isSafLocation(String location) => location.startsWith('content://');

/// 給人看的位置：SAF 顯示成 `儲存空間/資料夾路徑`，一般路徑原樣回傳。
String vaultLocationLabel(String location) {
  if (!isSafLocation(location)) return location;
  final segments = Uri.tryParse(location)?.pathSegments ?? const [];
  final treeIndex = segments.indexOf('tree');
  if (treeIndex < 0 || treeIndex + 1 >= segments.length) return location;
  // 形如 `primary:Obsidian_Vault/2027_Japan_Travel`
  final docId = segments[treeIndex + 1];
  final colon = docId.indexOf(':');
  if (colon < 0) return docId;
  final volume = docId.substring(0, colon);
  final path = docId.substring(colon + 1);
  final volumeName = volume == 'primary' ? '內部儲存空間' : volume;
  return path.isEmpty ? volumeName : '$volumeName/$path';
}

/// 旅途資料夾本身的名稱（路徑最後一段）
String vaultLocationName(String location) {
  final label = vaultLocationLabel(location);
  final parts = label.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty);
  return parts.isEmpty ? label : parts.last;
}

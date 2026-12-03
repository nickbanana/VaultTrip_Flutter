import '../../models/vault_schema.dart';
import '../schema/place_inserter.dart';
import 'vault_storage.dart';

/// 新景點清單放的資料夾（與範例景點同一處）
const placeListDirectory = '04_景點筆記';

final _badFileNameChars = RegExp(r'[\\/:*?"<>|\u0000-\u001f]');

/// 新清單的內容：標題加上 schema 裡所有放景點的區塊（都是空的）
String newPlaceListContent(String title, VaultSchema schema) {
  final headings = [
    for (final section in schema.placeList.sections)
      if (section.hasItems) '## ${section.heading}',
  ];
  return '# $title\n\n${headings.join('\n\n\n')}\n';
}

/// 在旅途資料夾裡建立一份空的景點清單，回傳檔案路徑。
/// 同名檔案已存在時不覆蓋，丟出 [PlaceInsertException]。
Future<String> createPlaceList({
  required VaultStorage storage,
  required VaultSchema schema,
  required String name,
}) async {
  final title = name.trim();
  if (title.isEmpty) throw const PlaceInsertException('清單名稱必填');
  if (title.startsWith('.') || _badFileNameChars.hasMatch(title)) {
    throw const PlaceInsertException('清單名稱不可包含 \\ / : * ? " < > | 或換行');
  }
  final path = '$placeListDirectory/$title.md';
  final created = await storage.createIfMissing(
    path,
    newPlaceListContent(title, schema),
  );
  if (!created) throw PlaceInsertException('已經有「$title」這份筆記');
  return path;
}

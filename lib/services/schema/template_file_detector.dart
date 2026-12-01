import '../../models/vault_schema.dart';
import '../markdown_parser_service.dart';

/// 舊版的模板檔（含 `{{…}}` placeholder）仍可能留在資料夾裡。
/// 它們不是旅途內容，不應該被當成行程或景點筆記。
class TemplateFileDetector {
  const TemplateFileDetector();

  /// 內文含有任何一個標記，就視為模板檔
  Set<String> markersOf(VaultSchema schema) {
    final keys = <String>{
      ...schema.dayItem.headerKeys,
      ...schema.placeItem.headerKeys,
      for (final field in [
        ...schema.dayItem.fields,
        ...schema.placeItem.fields,
      ])
        ...field.keys,
    };
    return {
      '{{${MarkdownParserService.multiEntityPrefixPlaceholder}',
      for (final key in keys) '{{$key}}',
    };
  }

  bool looksLikeTemplate(String content, Set<String> markers) =>
      markers.any(content.contains);
}

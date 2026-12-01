import '../../models/vault_schema.dart';
import '../markdown_parser_service.dart';

/// 由 schema 產生的四份舊版模板內容，格式與使用者原本的模板檔相同
class LegacyTemplateContents {
  final String itinerary;
  final String itineraryDay;
  final String locationList;
  final String locationItem;

  const LegacyTemplateContents({
    required this.itinerary,
    required this.itineraryDay,
    required this.locationList,
    required this.locationItem,
  });
}

/// 過渡用轉接器：把 [VaultSchema] 還原成舊版的四份模板文字，
/// 再交給既有的 [MarkdownParserService.analyzeTemplates] 分析。
///
/// 這讓 schema.yml 可以先取代模板檔，而 parser 與 UI 完全不用改。
/// 等 parser 改成直接讀 schema 後，這個轉接器就可以移除。
class SchemaTemplateAdapter {
  const SchemaTemplateAdapter();

  static final RegExp _headerPlaceholder = RegExp(r'\{([^{}]*)\}');

  LegacyTemplateContents toTemplates(VaultSchema schema) {
    return LegacyTemplateContents(
      itinerary: _compositeTemplate(
        schema.itinerary,
        _multiPlaceholder(
          MarkdownParserService.itineraryDayTemplatePlaceholder,
        ),
      ),
      itineraryDay: _itemTemplate(schema.dayItem),
      locationList: _compositeTemplate(
        schema.placeList,
        _multiPlaceholder(
          MarkdownParserService.locationItemTemplatePlaceholder,
        ),
      ),
      locationItem: _itemTemplate(schema.placeItem),
    );
  }

  String _multiPlaceholder(String templateName) =>
      '{{${MarkdownParserService.multiEntityPrefixPlaceholder}$templateName}}';

  /// 外層模板：每個區塊是 `## 標題`，有項目的區塊後面接 `{{多筆…}}`
  String _compositeTemplate(NoteSchema note, String itemsPlaceholder) {
    final buffer = StringBuffer();
    for (final section in note.sections) {
      buffer.writeln('## ${section.heading}');
      buffer.writeln();
      if (section.hasItems) buffer.writeln(itemsPlaceholder);
    }
    return buffer.toString();
  }

  /// 項目模板：第一行是標題，其餘是欄位行
  String _itemTemplate(ItemSchema item) {
    final buffer = StringBuffer();
    buffer.writeln(
      item.header.replaceAllMapped(
        _headerPlaceholder,
        (m) => '{{${m.group(1)!.trim()}}}',
      ),
    );
    for (final field in item.fields) {
      if (field.type == FieldType.checkbox) {
        // `- [x] 標籤`：方框內的字元是資料（x 或空白）
        buffer.writeln('- [{{${field.keys.single}}}] ${field.label}');
      } else {
        final values = field.keys.map((key) => '{{$key}}').join(', ');
        buffer.writeln('- ${field.label}：$values');
      }
    }
    return buffer.toString();
  }
}

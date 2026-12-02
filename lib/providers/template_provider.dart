import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/parsing_models.dart';
import '../models/vault_schema.dart';
import '../services/markdown_parser_service.dart';
import '../services/schema/schema_template_adapter.dart';
import 'schema_provider.dart';

/// 目前 schema 對應的解析藍圖。
/// 過渡期：由 schema 還原成舊版模板文字，再交給既有的 parser 分析。
final templateProvider = FutureProvider<Map<String, TemplateBlueprint>>((ref) async {
  final status = await ref.watch(schemaStatusProvider.future);
  final service = ref.read(markdownServiceProvider);
  final templates = const SchemaTemplateAdapter().toTemplates(status.schema);
  return service.analyzeTemplates(
    itineraryTplContent: templates.itinerary,
    itineraryDayTplContent: templates.itineraryDay,
    locationListTplContent: templates.locationList,
    locationItemTplContent: templates.locationItem,
    locationItemIdentityKey:
        status.schema.placeItem.roles[ItemRole.placeId]?.single,
  );
});

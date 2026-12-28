import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 顯示目前使用哪一份 schema，並在旅途資料夾缺少 schema.yml 時提供建立按鈕
class SchemaStatusCard extends StatelessWidget {
  final SchemaStatus status;
  final bool hasVault;
  final VoidCallback? onCreate;

  /// 旅途資料夾的 schema.yml 可用時，開編輯畫面
  final VoidCallback? onEdit;

  /// 內建 schema 新增、這份 schema.yml 還沒有的景點欄位
  final List<FieldSchema> missingFields;

  /// 按「加入缺少的欄位」
  final VoidCallback? onAddMissing;

  const SchemaStatusCard({
    super.key,
    required this.status,
    required this.hasVault,
    this.onCreate,
    this.onEdit,
    this.missingFields = const [],
    this.onAddMissing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasError = status.error != null;
    final String message;
    if (!hasVault) {
      message = AppLocalizations.of(context).schemaStatusNoFolder;
    } else if (hasError) {
      message = AppLocalizations.of(
        context,
      ).schemaStatusBroken('${status.error}');
    } else if (status.fileMissing) {
      message = AppLocalizations.of(context).schemaStatusMissing;
    } else {
      message = AppLocalizations.of(
        context,
      ).schemaStatusFolder('${status.schema.version}');
    }

    return Container(
      key: const Key('schema-status-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: hasError
            ? colors.errorContainer
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: const TextStyle(fontSize: 16)),
          if (hasVault && status.fileMissing) ...[
            const SizedBox(height: 10),
            ElevatedButton.icon(
              icon: const Icon(Icons.note_add_outlined),
              label: Text(AppLocalizations.of(context).schemaStatusCreate),
              onPressed: onCreate,
            ),
          ],
          if (status.origin == SchemaOrigin.folder &&
              missingFields.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              AppLocalizations.of(context).schemaMissingFields(
                missingFields
                    .map((f) => f.label)
                    .join(AppLocalizations.of(context).listSeparator),
              ),
              key: const Key('schema-missing-fields'),
            ),
            const SizedBox(height: 6),
            FilledButton.tonalIcon(
              key: const Key('schema-add-missing'),
              icon: const Icon(Icons.playlist_add),
              label: Text(AppLocalizations.of(context).addFieldsTitle),
              onPressed: onAddMissing,
            ),
          ],
          if (status.origin == SchemaOrigin.folder && onEdit != null) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('schema-edit'),
              icon: const Icon(Icons.edit_outlined),
              label: Text(AppLocalizations.of(context).schemaEdit),
              onPressed: onEdit,
            ),
          ],
        ],
      ),
    );
  }
}

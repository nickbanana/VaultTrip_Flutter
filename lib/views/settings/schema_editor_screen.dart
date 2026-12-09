import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart'
    show VaultEditConflict;
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/settings/time_tidy_actions.dart';

/// 分隔符號的常用選項；也可以自己輸入
const List<String> entrySeparatorChoices = ['-', ' - ', ' ~ ', '–', '～'];

/// 編輯旅途資料夾的 schema.yml。
///
/// 只改 schema.yml 裡對應的那個值（註解與排版保留），每次存檔前先備份原檔到
/// `.vault_trip/backups/`。目前可編輯：單日項目行首時間的分隔符號；其餘先唯讀顯示。
class SchemaEditorScreen extends ConsumerWidget {
  const SchemaEditorScreen({super.key});

  Future<void> _editSeparator(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _SeparatorDialog(initial: current),
    );
    if (value == null || value == current) return;
    try {
      final backup = await ref
          .read(schemaActionsProvider)
          .setEntryTimeSeparator(value);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            backup == null ? '沒有變動' : '已更新 schema.yml，原檔備份在 $backup',
          ),
        ),
      );
      // 既有行程有寫法和新設定不同的時間，才問要不要整理
      if (backup != null && context.mounted) {
        await TimeTidyActions(ref).offerAfterSchemaChange(context);
      }
    } on SchemaPatchException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } on VaultEditConflict {
      messenger.showSnackBar(
        const SnackBar(content: Text('schema.yml 剛被其他程式改過，請回上一頁重新進入再試')),
      );
    } on VaultStorageException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('無法寫入 schema.yml：$e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(schemaStatusProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('編輯 schema')),
      body: status.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(child: Text('無法載入 schema：$e')),
        data: (status) {
          if (status.origin != SchemaOrigin.folder) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                '目前沒有可以編輯的 schema.yml。請先在設定頁建立，或修正檔案內容。',
                key: Key('schema-editor-unavailable'),
              ),
            );
          }
          final schema = status.schema;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                '修改只會動 schema.yml 裡對應的那個值，註解與排版不變；存檔前會先把原檔備份在 '
                '.vault_trip/backups/。',
              ),
              const SizedBox(height: 16),
              _heading(context, '單日項目'),
              ListTile(
                key: const Key('schema-day-header'),
                title: const Text('標題'),
                subtitle: Text(schema.dayItem.header),
              ),
              ListTile(
                key: const Key('schema-entry-separator'),
                title: const Text('行首時間的分隔符號'),
                subtitle: Text(
                  '新寫入的時間範圍：09:00'
                  '${schema.dayItem.entryTime.separator}10:30',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editSeparator(
                  context,
                  ref,
                  schema.dayItem.entryTime.separator,
                ),
              ),
              ListTile(
                key: const Key('schema-time-tidy'),
                title: const Text('整理既有行程的時間寫法'),
                subtitle: Text(
                  '統一成 HH:mm（24 小時制），範圍用「${schema.dayItem.entryTime.separator}」；'
                  '先預覽、逐行勾選，修改前備份原檔',
                ),
                trailing: const Icon(Icons.cleaning_services_outlined),
                onTap: () => TimeTidyActions(ref).run(context),
              ),
              const SizedBox(height: 8),
              _heading(context, '行程筆記的區塊'),
              ..._sections(schema.itinerary, 'itinerary'),
              const SizedBox(height: 8),
              _heading(context, '景點清單的區塊'),
              ..._sections(schema.placeList, 'place-list'),
              const SizedBox(height: 8),
              _heading(context, '景點項目的欄位'),
              for (final field in schema.placeItem.fields)
                ListTile(
                  dense: true,
                  title: Text(field.label),
                  subtitle: Text(_typeLabel(field.type)),
                ),
              const SizedBox(height: 8),
              const Text('區塊與欄位目前只能查看，之後會陸續開放編輯。'),
            ],
          );
        },
      ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Iterable<Widget> _sections(NoteSchema note, String keyPrefix) sync* {
    for (var i = 0; i < note.sections.length; i++) {
      final section = note.sections[i];
      yield ListTile(
        key: Key('schema-$keyPrefix-section-$i'),
        dense: true,
        title: Text(section.heading),
        subtitle: Text(
          section.todos
              ? '待辦事項'
              : section.hasItems
              ? '項目清單'
              : '自由文字',
        ),
      );
    }
  }

  String _typeLabel(FieldType type) => switch (type) {
    FieldType.text => '文字',
    FieldType.link => '連結',
    FieldType.latlng => '經緯度',
    FieldType.number => '數字',
    FieldType.checkbox => '核取方塊',
  };
}

class _SeparatorDialog extends StatefulWidget {
  final String initial;
  const _SeparatorDialog({required this.initial});

  @override
  State<_SeparatorDialog> createState() => _SeparatorDialogState();
}

class _SeparatorDialogState extends State<_SeparatorDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? get _problem {
    final p = SchemaLoader.entrySeparatorProblem(_controller.text);
    return p == null ? null : '分隔符號${p.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    return AlertDialog(
      title: const Text('行首時間的分隔符號'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final choice in entrySeparatorChoices)
                ChoiceChip(
                  key: Key(
                    'separator-choice-${entrySeparatorChoices.indexOf(choice)}',
                  ),
                  label: Text(
                    '09:00$choice'
                    '10:30',
                  ),
                  selected: _controller.text == choice,
                  onSelected: (_) => setState(() => _controller.text = choice),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('separator-input'),
            controller: _controller,
            decoration: InputDecoration(
              labelText: '自訂（前後空白會保留）',
              errorText: problem,
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            '只影響之後新寫入的時間；已有的時間不會被改動。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('separator-save'),
          onPressed: problem == null
              ? () => Navigator.pop(context, _controller.text)
              : null,
          child: const Text('儲存'),
        ),
      ],
    );
  }
}

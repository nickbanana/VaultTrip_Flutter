import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart'
    show fieldLabelProblem;
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart'
    show VaultEditConflict;
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/settings/schema_migration_actions.dart';
import 'package:vault_trip/views/settings/time_tidy_actions.dart';

/// 分隔符號的常用選項；也可以自己輸入
const List<String> entrySeparatorChoices = ['-', ' - ', ' ~ ', '–', '～'];

/// 編輯旅途資料夾的 schema.yml。
///
/// 只改 schema.yml 裡對應的那個值（註解與排版保留），每次存檔前先備份原檔到
/// `.vault_trip/backups/`。目前可編輯：單日項目行首時間的分隔符號；其餘先唯讀顯示。
class SchemaEditorScreen extends ConsumerWidget {
  const SchemaEditorScreen({super.key});

  /// 存檔流程：成功就顯示備份位置，再依新舊 schema 的差異提示整理或遷移既有筆記
  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    Future<String?> Function() action, {
    required VaultSchema before,
    bool tidyTimes = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final backup = await action();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            backup == null ? '沒有變動' : '已更新 schema.yml，原檔備份在 $backup',
          ),
        ),
      );
      if (backup == null || !context.mounted) return;
      // 既有行程有寫法和新設定不同的時間，才問要不要整理
      if (tidyTimes) {
        await TimeTidyActions(ref).offerAfterSchemaChange(context);
      }
      // 區塊或欄位改名：既有筆記裡的寫法要一起改，否則會對不上
      if (!context.mounted) return;
      final after = (await ref.read(schemaStatusProvider.future)).schema;
      if (!context.mounted) return;
      await SchemaMigrationActions(
        ref,
      ).offerAfterSchemaChange(context, before: before, after: after);
    } on SchemaPatchException catch (e) {
      // 可能是檔案在 App 外改過：重新載入，畫面換成最新的內容
      ref.invalidate(schemaStatusProvider);
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } on VaultEditConflict {
      messenger.showSnackBar(
        const SnackBar(content: Text('schema.yml 剛被其他程式改過，請回上一頁重新進入再試')),
      );
    } on VaultStorageException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('無法寫入 schema.yml：$e')));
    }
  }

  Future<void> _editSeparator(
    BuildContext context,
    WidgetRef ref,
    VaultSchema schema,
  ) async {
    final current = schema.dayItem.entryTime.separator;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _SeparatorDialog(initial: current),
    );
    if (value == null || value == current || !context.mounted) return;
    await _save(
      context,
      ref,
      () => ref.read(schemaActionsProvider).setEntryTimeSeparator(value),
      before: schema,
      tidyTimes: true,
    );
  }

  Future<void> _editRate(
    BuildContext context,
    WidgetRef ref,
    VaultSchema schema,
  ) async {
    final current = schema.dayItem.expenses.rate;
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _RateDialog(
        unit: schema.dayItem.expenses.unit,
        rateUnit: schema.dayItem.expenses.rateUnit,
        initial: current,
        fetcher: ref.read(exchangeRateFetcherProvider),
      ),
    );
    if (value == null || value == current || !context.mounted) return;
    await _save(
      context,
      ref,
      () => ref.read(schemaActionsProvider).setExpenseRate(value),
      before: schema,
    );
  }

  Future<void> _editFolder(
    BuildContext context,
    WidgetRef ref,
    VaultSchema schema,
    NoteFolderKind kind,
  ) async {
    final directories = await ref.read(vaultDirectoriesProvider.future);
    if (!context.mounted) return;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _FolderDialog(
        kind: kind,
        initial: schema.folders.of(kind),
        directories: directories,
      ),
    );
    if (value == null || !context.mounted) return;
    await _save(
      context,
      ref,
      () => ref.read(schemaActionsProvider).setNoteFolder(kind, value),
      before: schema,
    );
  }

  Future<void> _renameSection(
    BuildContext context,
    WidgetRef ref,
    VaultSchema schema,
    SchemaNoteKind note,
    int index,
  ) async {
    final sections = noteSchemaOf(schema, note).sections;
    final current = sections[index].heading;
    final others = {
      for (final (i, s) in sections.indexed)
        if (i != index) s.heading,
    };
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        title: '區塊標題',
        initial: current,
        problem: (text) {
          final t = text.trim();
          if (t.isEmpty) return '標題不可以空白';
          if (others.contains(t)) return '已經有同名的區塊';
          return null;
        },
        hint: '改名後，既有筆記裡的標題可以一起改。',
      ),
    );
    if (value == null || value == current || !context.mounted) return;
    await _save(
      context,
      ref,
      () => ref
          .read(schemaActionsProvider)
          .renameSection(
            note: note,
            index: index,
            from: current,
            heading: value,
          ),
      before: schema,
    );
  }

  Future<void> _renameField(
    BuildContext context,
    WidgetRef ref,
    VaultSchema schema,
    int index,
  ) async {
    final fields = schema.placeItem.fields;
    final current = fields[index].label;
    final others = {
      for (final (i, f) in fields.indexed)
        if (i != index) f.label,
    };
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        title: '欄位標籤',
        initial: current,
        problem: (text) {
          final p = fieldLabelProblem(text);
          if (p != null) return p;
          if (others.contains(text.trim())) return '已經有同名的欄位';
          return null;
        },
        hint: '只改標籤；改名後，既有筆記裡的欄位行可以一起改。',
      ),
    );
    if (value == null || value == current || !context.mounted) return;
    await _save(
      context,
      ref,
      () => ref
          .read(schemaActionsProvider)
          .renamePlaceFieldLabel(index, current, value),
      before: schema,
    );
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
                onTap: () => _editSeparator(context, ref, schema),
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
              ListTile(
                key: const Key('schema-expense-rate'),
                title: const Text('花費的匯率'),
                subtitle: Text(
                  schema.dayItem.expenses.rate == null
                      ? '沒有設定匯率，不換算'
                      : '1 ${schema.dayItem.expenses.unit} ≈ '
                            '${schema.dayItem.expenses.rate} '
                            '${schema.dayItem.expenses.rateUnit}（固定匯率，只求大概）',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editRate(context, ref, schema),
              ),
              const SizedBox(height: 8),
              _heading(context, '新筆記的位置'),
              for (final kind in NoteFolderKind.values)
                ListTile(
                  key: Key('schema-folder-${kind.yamlName}'),
                  title: Text(kind.label),
                  subtitle: Text(switch (schema.folders.of(kind)) {
                    null => '沒有設定，依現有的筆記判斷',
                    '' => '最上層',
                    final folder => '$folder/',
                  }),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editFolder(context, ref, schema, kind),
                ),
              const SizedBox(height: 8),
              _heading(context, '行程筆記的區塊'),
              ..._sections(
                context,
                ref,
                schema,
                SchemaNoteKind.itinerary,
                'itinerary',
              ),
              const SizedBox(height: 8),
              _heading(context, '景點清單的區塊'),
              ..._sections(
                context,
                ref,
                schema,
                SchemaNoteKind.placeList,
                'place-list',
              ),
              const SizedBox(height: 8),
              _heading(context, '景點項目的欄位'),
              for (final (i, field) in schema.placeItem.fields.indexed)
                ListTile(
                  key: Key('schema-field-$i'),
                  dense: true,
                  title: Text(field.label),
                  subtitle: Text(_typeLabel(field.type)),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _renameField(context, ref, schema, i),
                ),
              const SizedBox(height: 8),
              const Text('區塊標題與欄位標籤可以改名（點一下）；其他設定目前只能查看，之後會陸續開放編輯。'),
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

  Iterable<Widget> _sections(
    BuildContext context,
    WidgetRef ref,
    VaultSchema schema,
    SchemaNoteKind kind,
    String keyPrefix,
  ) sync* {
    final note = noteSchemaOf(schema, kind);
    for (var i = 0; i < note.sections.length; i++) {
      final section = note.sections[i];
      yield ListTile(
        trailing: const Icon(Icons.edit_outlined),
        onTap: () => _renameSection(context, ref, schema, kind, i),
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

/// 輸入新筆記的資料夾，或從旅途現有的資料夾選
class _FolderDialog extends StatefulWidget {
  final NoteFolderKind kind;
  final String? initial;
  final List<String> directories;
  const _FolderDialog({
    required this.kind,
    required this.initial,
    required this.directories,
  });

  @override
  State<_FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<_FolderDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = SchemaLoader.folderProblem(widget.kind, _controller.text);
    return AlertDialog(
      title: Text('新的${widget.kind.label}放哪裡'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('schema-folder-input'),
              controller: _controller,
              decoration: InputDecoration(
                labelText: '資料夾',
                helperText: widget.kind == NoteFolderKind.wishlist
                    ? '還不存在的，第一次新增時會建立'
                    : '空白是最上層；還不存在的，第一次新增時會建立',
                helperMaxLines: 2,
                errorText: problem,
                errorMaxLines: 2,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final d in widget.directories)
                  ActionChip(
                    label: Text(d),
                    onPressed: () => setState(() => _controller.text = d),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '只影響之後新增的，現有的筆記不會搬動。',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('schema-folder-save'),
          onPressed: problem != null
              ? null
              : () => Navigator.pop(context, _controller.text),
          child: const Text('儲存'),
        ),
      ],
    );
  }
}

class _RateDialog extends StatefulWidget {
  final String unit;
  final String rateUnit;
  final double? initial;
  final ExchangeRateFetcher fetcher;
  const _RateDialog({
    required this.unit,
    required this.rateUnit,
    required this.initial,
    required this.fetcher,
  });

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial?.toString() ?? '',
  );
  late final TextEditingController _from = TextEditingController(
    text: currencyCodeOf(widget.unit) ?? '',
  );
  late final TextEditingController _to = TextEditingController(
    text: currencyCodeOf(widget.rateUnit) ?? '',
  );
  bool _loading = false;

  /// 更新後的提示（成功或失敗原因）
  String? _note;
  bool _noteIsError = false;

  @override
  void dispose() {
    _controller.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  double? get _value {
    final v = double.tryParse(_controller.text.trim());
    return v != null && v.isFinite && v > 0 ? v : null;
  }

  static final _code = RegExp(r'^[A-Za-z]{3}$');

  bool get _canFetch =>
      !_loading &&
      _code.hasMatch(_from.text.trim()) &&
      _code.hasMatch(_to.text.trim());

  /// 抓最新匯率填進輸入框；不會直接存，使用者看過按「儲存」才寫入
  Future<void> _fetch() async {
    final from = _from.text.trim().toUpperCase();
    final to = _to.text.trim().toUpperCase();
    setState(() {
      _loading = true;
      _note = null;
    });
    try {
      final fetched = await widget.fetcher(from, to);
      if (!mounted) return;
      setState(() {
        _controller.text = fetched.rate.toString();
        _note =
            '已填入 ${fetched.date ?? '最新'} 的匯率（$from → $to），'
            '確認後按「儲存」才會寫入';
        _noteIsError = false;
      });
    } on ExchangeRateException catch (e) {
      if (!mounted) return;
      setState(() {
        _note = e.message;
        _noteIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _note = '更新失敗，沿用原本的匯率';
        _noteIsError = true;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('花費的匯率'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('expense-rate-input'),
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: '1 ${widget.unit} = 幾 ${widget.rateUnit}',
                errorText: _controller.text.trim().isNotEmpty && _value == null
                    ? '請輸入大於 0 的數字'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Text('從網路更新', style: theme.textTheme.labelMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('expense-rate-from'),
                    controller: _from,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: '幣別代碼',
                      hintText: 'JPY',
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.arrow_forward, size: 18),
                ),
                Expanded(
                  child: TextField(
                    key: const Key('expense-rate-to'),
                    controller: _to,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: '換算成',
                      hintText: 'TWD',
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const Key('expense-rate-fetch'),
                onPressed: _canFetch ? _fetch : null,
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync, size: 18),
                label: const Text('更新匯率'),
              ),
            ),
            if (_note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _note!,
                  key: const Key('expense-rate-note'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _noteIsError
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          key: const Key('expense-rate-confirm'),
          onPressed: _value == null
              ? null
              : () => Navigator.pop(context, _value),
          child: const Text('儲存'),
        ),
      ],
    );
  }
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

/// 改一個名稱（區塊標題、欄位標籤）的對話框；[problem] 回傳不能存的原因
class _NameDialog extends StatefulWidget {
  final String title;
  final String initial;
  final String hint;
  final String? Function(String text) problem;
  const _NameDialog({
    required this.title,
    required this.initial,
    required this.hint,
    required this.problem,
  });

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final problem = widget.problem(_controller.text);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('name-input'),
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(errorText: problem),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(widget.hint, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('name-save'),
          onPressed: problem == null
              ? () => Navigator.pop(context, _controller.text.trim())
              : null,
          child: const Text('儲存'),
        ),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';

/// 單日無法定位時的說明（內容已被改過）
const dayNotEditableMessage = '這一天無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改';

/// 編輯單日標題底下的內容（儲存成功 pop(true)）。
/// 只換掉這一天標題之後的文字，檔案其他地方不動。
class EditDayScreen extends ConsumerStatefulWidget {
  /// 行程筆記的路徑（相對於旅途資料夾）
  final String filePath;

  /// 單日標題，例如 `### 📆 2025/10/18（六）`
  final String title;

  final DayRef day;

  /// 標題行之後的現有內容
  final String initialBody;

  const EditDayScreen({
    super.key,
    required this.filePath,
    required this.title,
    required this.day,
    required this.initialBody,
  });

  @override
  ConsumerState<EditDayScreen> createState() => _EditDayScreenState();
}

class _EditDayScreenState extends ConsumerState<EditDayScreen> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialBody,
  );
  final FocusNode _focus = FocusNode();
  bool _saving = false;

  /// 使用者已確認放棄修改；讓返回不再被攔截
  bool _discarded = false;

  bool get _dirty => _controller.text != widget.initialBody;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _showMessage(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// 在游標處插入 [text]（有選取就取代選取的文字）；沒有游標時接在最後
  void _insert(String text) {
    final value = _controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    _controller.value = TextEditingValue(
      text: value.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context);
    if (!mounted) return;
    if (link != null) _insert(link);
    _focus.requestFocus();
  }

  Future<void> _save() async {
    if (_saving) return;
    final schema = ref.read(activeSchemaProvider);
    if (schema == null) return;
    setState(() => _saving = true);
    try {
      final notes = ref.read(parsedNotesProvider.notifier);
      await editDayBody(
        storage: await ref.read(vaultStorageProvider.future),
        path: widget.filePath,
        schema: schema,
        ref: widget.day,
        body: _controller.text,
      );
      // 已經寫入成功；重新載入失敗不算儲存失敗（行程頁可以下拉重整）
      try {
        await notes.updateNotes();
      } catch (e) {
        debugPrint('重新載入筆記失敗: $e');
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DayNotFoundException {
      if (mounted) _showMessage(dayNotEditableMessage);
    } on VaultEditConflict {
      if (mounted) _showMessage('檔案剛被修改，請再試一次');
    } catch (e) {
      if (mounted) _showMessage('儲存失敗：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('放棄修改？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('繼續編輯'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('放棄'),
          ),
        ],
      ),
    );
    if (discard != true || !mounted) return;
    setState(() => _discarded = true);
    // 等 PopScope 以 canPop: true 重建之後再返回
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty || _saving || _discarded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title.replaceFirst(RegExp(r'^#+\s*'), '')),
          actions: [
            IconButton(
              tooltip: '儲存',
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  enabled: !_saving,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(
                    hintText: '這一天的行程（Markdown）',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving ? null : _pickPlace,
                    icon: const Icon(Icons.place_outlined),
                    label: const Text('引用景點'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

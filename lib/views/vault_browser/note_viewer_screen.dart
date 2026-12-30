import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

enum _ShareMode { copy, text, file }

class NoteViewerScreen extends ConsumerWidget {
  final String filePath;

  /// 開啟後要捲動到的標題，格式為 `#標題` 或 `#A#B`
  final String subpath;
  const NoteViewerScreen({
    super.key,
    required this.filePath,
    this.subpath = '',
  });

  /// 重新讀取檔案內容
  Future<void> _refresh(WidgetRef ref) async {
    try {
      ref.invalidate(noteContentProvider(filePath));
      await ref.read(noteContentProvider(filePath).future);
    } catch (_) {
      // 錯誤由 build 中的 when 顯示
    }
  }

  Future<void> _share(
    BuildContext context,
    WidgetRef ref,
    String content,
    _ShareMode mode,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final sharer = ref.read(noteSharerProvider);
    final name = p.basename(filePath);
    try {
      switch (mode) {
        case _ShareMode.copy:
          await Clipboard.setData(ClipboardData(text: content));
          messenger.showMessage(l10n.viewerCopied);
        case _ShareMode.text:
          await sharer.shareText(
            content,
            title: p.basenameWithoutExtension(filePath),
          );
        case _ShareMode.file:
          await sharer.shareFile(content, fileName: name);
      }
    } catch (e) {
      recordError(e);
      messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncContent = ref.watch(noteContentProvider(filePath));
    return Scaffold(
      appBar: AppBar(
        title: Text(p.basename(filePath)),
        actions: [
          if (asyncContent.hasValue)
            PopupMenuButton<_ShareMode>(
              key: Key('note-share'),
              tooltip: AppLocalizations.of(context).viewerShare,
              icon: Icon(Icons.share),
              onSelected: (mode) =>
                  _share(context, ref, asyncContent.requireValue, mode),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _ShareMode.copy,
                  child: Text(AppLocalizations.of(context).viewerCopyMarkdown),
                ),
                PopupMenuItem(
                  value: _ShareMode.text,
                  child: Text(AppLocalizations.of(context).viewerShareText),
                ),
                PopupMenuItem(
                  value: _ShareMode.file,
                  child: Text(AppLocalizations.of(context).viewerShareFile),
                ),
              ],
            ),
        ],
      ),
      body: asyncContent.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => RefreshIndicator(
          onRefresh: () => _refresh(ref),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16.0),
            children: [
              Text(AppLocalizations.of(context).viewerReadFailed('$error')),
            ],
          ),
        ),
        data: (content) => RefreshIndicator(
          onRefresh: () => _refresh(ref),
          child: VaultMarkdownWidget(
            data: content,
            sourcePath: filePath,
            subpath: subpath,
            padding: const EdgeInsets.all(8.0),
            // 內容不足一頁時也能下拉
            physics: const AlwaysScrollableScrollPhysics(),
          ),
        ),
      ),
    );
  }
}

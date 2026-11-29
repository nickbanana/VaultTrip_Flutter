import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';

class NoteViewerScreen extends ConsumerWidget {
  final String filePath;

  /// 開啟後要捲動到的標題，格式為 `#標題` 或 `#A#B`
  final String subpath;
  const NoteViewerScreen({
    super.key,
    required this.filePath,
    this.subpath = '',
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncContent = ref.watch(noteContentProvider(filePath));
    return Scaffold(
      appBar: AppBar(
        title: Text(p.basename(filePath)),
      ),
      body: asyncContent.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text('讀取檔案失敗:\n$error'),
          )
        ),
        data: (content) => VaultMarkdownWidget(
          data: content,
          sourcePath: filePath,
          subpath: subpath,
          padding: const EdgeInsets.all(8.0),
        ),
      ),
    );
  }
}

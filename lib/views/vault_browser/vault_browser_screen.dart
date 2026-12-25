import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../providers/settings_provider.dart';
import '../../providers/vault_provider.dart';
import 'note_viewer_screen.dart';

class VaultBrowserScreen extends ConsumerWidget {
  final bool isSelectMode;
  const VaultBrowserScreen({super.key, this.isSelectMode = false});

  /// 標題：資料夾名稱；根目錄用旅途資料夾本身的名稱
  String _title(String? currentPath, String? vaultPath) {
    if (currentPath == null) return isSelectMode ? '選擇模板檔案' : '筆記瀏覽';
    if (currentPath.isEmpty) {
      return (vaultPath == null || vaultPath.isEmpty)
          ? '筆記瀏覽'
          : vaultLocationName(vaultPath);
    }
    return p.basename(currentPath);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vaultState = ref.watch(vaultProvider);
    final vaultNotifier = ref.read(vaultProvider.notifier);
    // final provider = context.watch<VaultProvider>();
    return PopScope(
      canPop: !vaultState.canNavigateBack,
      onPopInvokedWithResult: (bool didPop, result) {
        if (!didPop) {
          vaultNotifier.navigateBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: vaultState.canNavigateBack
              ? IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => vaultNotifier.navigateBack(),
                )
              : null,
          title: Text(
            _title(
              vaultState.currentPath,
              ref.watch(settingsProvider).value?.vaultPath,
            ),
          ),
        ),
        body: vaultState.isLoading
            ? const Center(child: CircularProgressIndicator())
            : vaultState.error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('無法讀取資料夾：${vaultState.error}'),
                ),
              )
            : ListView.builder(
                itemCount: vaultState.currentFiles.length,
                itemBuilder: (context, index) {
                  final entry = vaultState.currentFiles[index];
                  final isDirectory = entry.isDirectory;

                  return ListTile(
                    leading: Icon(
                      isDirectory ? Icons.folder : Icons.article_outlined,
                    ),
                    title: Text(entry.name), // 只顯示檔名
                    onTap: () {
                      if (isDirectory) {
                        // 如果是資料夾，呼叫導覽方法
                        vaultNotifier.navigateToDirectory(entry.path);
                      } else if (isSelectMode) {
                        Navigator.of(context).pop(entry.path);
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                NoteViewerScreen(filePath: entry.path),
                          ),
                        );
                      }
                    },
                  );
                },
              ),
      ),
    );
  }
}

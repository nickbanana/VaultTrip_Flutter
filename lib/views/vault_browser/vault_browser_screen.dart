import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../providers/settings_provider.dart';
import '../../providers/vault_provider.dart';
import 'note_viewer_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

class VaultBrowserScreen extends ConsumerWidget {
  const VaultBrowserScreen({super.key});

  /// 標題：資料夾名稱；根目錄用旅途資料夾本身的名稱
  String _title(BuildContext context, String? currentPath, String? vaultPath) {
    if (currentPath == null) {
      return AppLocalizations.of(context).settingsBrowseNotes;
    }
    if (currentPath.isEmpty) {
      return (vaultPath == null || vaultPath.isEmpty)
          ? AppLocalizations.of(context).settingsBrowseNotes
          : vaultLocationName(vaultPath);
    }
    return p.basename(currentPath);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vaultState = ref.watch(vaultProvider);
    final vaultNotifier = ref.read(vaultProvider.notifier);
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
              context,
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
                  child: Text(
                    AppLocalizations.of(
                      context,
                    ).folderReadFailed(vaultState.error!),
                  ),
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
                        vaultNotifier.navigateToDirectory(entry.path);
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

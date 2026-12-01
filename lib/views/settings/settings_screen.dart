import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/widgets/settings/path_container.dart';
import 'package:vault_trip/widgets/settings/schema_status_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _createSchema(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref.read(schemaActionsProvider).createFolderSchema();
      messenger.showSnackBar(
        SnackBar(
          content: Text(created ? '已建立 schema.yml' : '資料夾內已有 schema.yml，未覆蓋'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('無法建立 schema.yml：$e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsState = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    return settingsState.when(
      data: (settingsState) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('設定'),
          ),
          body: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ListView(
              children: [
                const Text(
                  'Obsidian Vault 路徑',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                PathContainer(
                  path: settingsState.vaultPath,
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 10),
                // 選擇路徑的按鈕
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.folder_open),
                      label: const Text('選擇 Vault 資料夾'),
                      onPressed: () {
                        // 按下按鈕時，呼叫 Provider 的方法來處理邏輯
                        // 這裡使用 context.read 是因為我們在一個 callback 中，不需要監聽變化
                        settingsNotifier.selectAndSaveVaultPath();
                      },
                    ),
                    // 清除路徑的按鈕 (可選)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: const Text(
                        '清除路徑設定',
                        style: TextStyle(color: Colors.red),
                      ),
                      onPressed: () {
                        settingsNotifier.clearVaultPath();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.check),
                      label: const Text('檢查並授予權限'),
                      onPressed: () async {
                        // 請求權限
                        var storageStatus = await Permission.storage.status;
                        if (!storageStatus.isGranted) {
                          await Permission.storage.request();
                        }

                        var manageStatus =
                            await Permission.manageExternalStorage.status;
                        if (!manageStatus.isGranted) {
                          // 這個權限比較特殊，通常需要引導使用者去設定頁開啟
                          await Permission.manageExternalStorage.request();
                        }
                        // 檢查最終狀態並提示使用者
                        if (await Permission.manageExternalStorage.isGranted &&
                            context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已獲得所有檔案存取權限！')),
                          );
                        } else {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('權限不足，無法讀取檔案。')),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
                const Divider(height: 16),
                const Text(
                  '旅途 schema',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                ref
                    .watch(schemaStatusProvider)
                    .when(
                      data: (status) => SchemaStatusCard(
                        status: status,
                        hasVault: (settingsState.vaultPath ?? '').isNotEmpty,
                        onCreate: () => _createSchema(context, ref),
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (e, s) => Text('無法載入 schema：$e'),
                    ),
              ],
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, s) => Center(child: Text('Error: $e')),
    );
  }
}

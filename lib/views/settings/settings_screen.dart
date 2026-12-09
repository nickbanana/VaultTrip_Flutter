import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/theme/app_theme.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/widgets/settings/folder_onboarding.dart';
import 'package:vault_trip/widgets/settings/path_container.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';
import 'package:vault_trip/widgets/settings/schema_status_card.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _createSchema(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref
          .read(schemaActionsProvider)
          .createFolderSchema();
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
          appBar: AppBar(title: const Text('設定')),
          body: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ListView(
              children: [
                const Text(
                  '旅途資料夾',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                PathContainer(
                  path: settingsState.vaultPath == null
                      ? null
                      : vaultLocationLabel(settingsState.vaultPath!),
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                ref
                    .watch(vaultAccessProvider)
                    .maybeWhen(
                      data: (access) => switch (access) {
                        VaultAccess.lost => const _AccessNotice(
                          '資料夾的存取授權已失效（被撤銷，或資料夾被刪除、移走）。請重新選擇資料夾。',
                        ),
                        VaultAccess.legacyPath => const _AccessNotice(
                          '這是舊版設定的檔案路徑，新版不再要求「所有檔案存取」權限，請重新選擇資料夾。',
                        ),
                        _ => const SizedBox.shrink(),
                      },
                      orElse: () => const SizedBox.shrink(),
                    ),
                const SizedBox(height: 10),
                // 選擇路徑的按鈕
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ElevatedButton.icon(
                      icon: const Icon(Icons.folder_open),
                      label: const Text('選擇旅途資料夾'),
                      onPressed: () => pickFolderWithOnboarding(context, ref),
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
                const Divider(height: 16),
                const Text(
                  '外觀',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final mode in AppThemeMode.values)
                      ChoiceChip(
                        label: Text(mode.label),
                        selected: ref.watch(themeProvider) == mode,
                        onSelected: (_) =>
                            ref.read(themeProvider.notifier).select(mode),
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
                        onEdit: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SchemaEditorScreen(),
                          ),
                        ),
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

class _AccessNotice extends StatelessWidget {
  final String message;
  const _AccessNotice(this.message);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

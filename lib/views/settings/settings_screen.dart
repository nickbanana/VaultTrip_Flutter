import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/app_update_provider.dart';
import 'package:vault_trip/providers/reminder_provider.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/theme/app_theme.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/widgets/settings/folder_onboarding.dart';
import 'package:vault_trip/widgets/settings/path_container.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';
import 'package:vault_trip/widgets/settings/schema_status_card.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';

/// 待辦提醒的開關。開啟時請求通知權限，沒授予就維持關閉並說明
class _ReminderTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(remindersEnabledProvider).value ?? false;
    return SwitchListTile(
      key: const Key('reminders-switch'),
      contentPadding: EdgeInsets.zero,
      title: const Text('待辦提醒'),
      subtitle: const Text(
        '待辦寫了 ⏰ 時間，就在那個時間跳出通知。可能晚幾分鐘。'
        '提醒依手機目前的時區計算，每次打開 app 會重新排程；'
        '在 Obsidian 改了待辦，要打開 app 才會更新通知。',
      ),
      value: enabled,
      onChanged: (value) async {
        final messenger = ScaffoldMessenger.of(context);
        final ok = await ref.read(reminderControllerProvider).setEnabled(value);
        if (value && !ok) {
          messenger.showSnackBar(
            const SnackBar(content: Text('沒有通知權限，無法開啟提醒。請到系統設定允許通知。')),
          );
        }
      },
    );
  }
}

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
                _SettingsSection(
                  title: '旅途資料',
                  children: [
                    const _SubHeading('旅途資料夾'),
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        ElevatedButton.icon(
                          icon: const Icon(Icons.folder_open),
                          label: const Text('選擇旅途資料夾'),
                          onPressed: () =>
                              pickFolderWithOnboarding(context, ref),
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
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
                    const Divider(height: 28),
                    const _SubHeading('旅途 schema'),
                    ref
                        .watch(schemaStatusProvider)
                        .when(
                          data: (status) => SchemaStatusCard(
                            status: status,
                            hasVault:
                                (settingsState.vaultPath ?? '').isNotEmpty,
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
                _SettingsSection(
                  title: '顯示',
                  children: [
                    const _SubHeading('外觀'),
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
                    const Divider(height: 28),
                    const _SubHeading('時間軸大小'),
                    Text(
                      '單日頁時間軸每小時的高度，會記住上次的選擇。單日頁右上角的放大鏡也能切換。',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (i, level) in timelineZoomLevels.indexed)
                          ChoiceChip(
                            key: Key('timeline-zoom-$i'),
                            label: Text(level.label),
                            selected: ref.watch(timelineZoomProvider) == i,
                            onSelected: (_) => ref
                                .read(timelineZoomProvider.notifier)
                                .select(i),
                          ),
                      ],
                    ),
                  ],
                ),
                if (ref.watch(reminderBackendProvider).supported)
                  _SettingsSection(title: '提醒', children: [_ReminderTile()]),
                if (ref.watch(appUpdateBackendProvider).supported)
                  _SettingsSection(
                    title: 'App 更新',
                    children: [
                      Text(
                        '啟動時會自動檢查 Google Play 有沒有新版。只有從 Google Play 安裝的版本才能更新。',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const Key('check-update-button'),
                          icon: const Icon(Icons.system_update),
                          label: const Text('檢查更新'),
                          onPressed: () => checkForAppUpdate(
                            ref,
                            ScaffoldMessenger.of(context),
                            manual: true,
                          ),
                        ),
                      ),
                    ],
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

/// 設定頁的一個分類：標題加上一張卡片，把同類的設定收在一起
class _SettingsSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SettingsSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 卡片內的小標題
class _SubHeading extends StatelessWidget {
  final String text;
  const _SubHeading(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

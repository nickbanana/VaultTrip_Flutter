import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/app_update_provider.dart';
import 'package:vault_trip/providers/reminder_provider.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/widgets/settings/language_picker.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/theme/app_theme.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/widgets/settings/folder_onboarding.dart';
import 'package:vault_trip/widgets/settings/path_container.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';
import 'package:vault_trip/views/vault_browser/vault_browser_screen.dart';
import 'package:vault_trip/widgets/settings/schema_status_card.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';

/// 待辦提醒的開關。開啟時請求通知權限，沒授予就維持關閉並說明；
/// 開啟後引導使用者允許精確鬧鐘、關掉電池最佳化，提醒才準時。
class _ReminderTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(remindersEnabledProvider).value ?? false;
    final backend = ref.watch(reminderBackendProvider);
    // 還在查（null）時先不顯示警告，免得閃一下
    final exact = ref.watch(exactAlarmsAllowedProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('reminders-switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text('待辦提醒'),
          subtitle: const Text(
            '待辦寫了 ⏰ 時間，就在那個時間跳出通知。'
            '沒標 JST 的提醒依手機目前的時區計算，換時區會自動重排；'
            '在 Obsidian 改了待辦，要打開 app 才會更新通知。',
          ),
          value: enabled,
          onChanged: (value) async {
            final messenger = ScaffoldMessenger.of(context);
            final ok = await ref
                .read(reminderControllerProvider)
                .setEnabled(value);
            if (value && !ok) {
              messenger.showSnackBar(
                const SnackBar(content: Text('沒有通知權限，無法開啟提醒。請到系統設定允許通知。')),
              );
            }
          },
        ),
        if (enabled && backend.supported) ...[
          if (exact == false)
            ListTile(
              key: const Key('reminders-exact-tile'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.alarm_off_outlined),
              title: const Text('精確提醒未開啟'),
              subtitle: const Text(
                '目前提醒可能會晚，螢幕關著時可能晚更久。允許「鬧鐘與提醒」後會準時，狀態列會多一個鬧鐘圖示。',
              ),
              trailing: TextButton(
                key: const Key('reminders-exact-button'),
                onPressed: backend.requestExactAlarms,
                child: const Text('前往開啟'),
              ),
            ),
          ListTile(
            key: const Key('reminders-battery-tile'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.battery_saver_outlined),
            title: const Text('電池最佳化'),
            subtitle: const Text('部分手機的省電機制會延後或清掉提醒。把本 app 設成「不限制」比較可靠。'),
            trailing: TextButton(
              key: const Key('reminders-battery-button'),
              onPressed: backend.openBatterySettings,
              child: const Text('前往設定'),
            ),
          ),
        ],
      ],
    );
  }
}

/// 進階：診斷紀錄的開關、分享與清除
class _DiagnosticsTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(diagnosticsProvider);
    final notifier = ref.read(diagnosticsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const Key('diagnostics-log-switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Log'),
          subtitle: const Text('記錄全部 log（含效能），出問題時用'),
          value: flags.log,
          onChanged: notifier.setLog,
        ),
        SwitchListTile(
          key: const Key('diagnostics-perf-switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text('效能'),
          subtitle: const Text('只記效能相關紀錄，例如重新解析旅途資料夾花多久'),
          value: flags.perf || flags.log,
          onChanged: flags.log ? null : notifier.setPerf,
        ),
        const SizedBox(height: 4),
        Text(
          '紀錄存在 App 內部，不會寫進旅途資料夾；超過約 1 MB 會捨棄最舊的。',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('diagnostics-share-button'),
              icon: const Icon(Icons.ios_share),
              label: const Text('分享紀錄'),
              onPressed: () async {
                final text = await ref.read(diagnosticsLogProvider).read();
                if (text.isEmpty) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('目前沒有紀錄')),
                  );
                  return;
                }
                await ref
                    .read(noteSharerProvider)
                    .shareFile(text, fileName: 'vault_trip_log.txt');
              },
            ),
            OutlinedButton.icon(
              key: const Key('diagnostics-clear-button'),
              icon: const Icon(Icons.delete_outline),
              label: const Text('清除紀錄'),
              onPressed: () async {
                await ref.read(diagnosticsLogProvider).clear();
                messenger.showSnackBar(const SnackBar(content: Text('已清除紀錄')));
              },
            ),
          ],
        ),
      ],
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

  /// 預覽要補的欄位，確認後備份 schema.yml 再寫入
  Future<void> _addMissingFields(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final missing = ref.read(missingPlaceFieldsProvider).value ?? const [];
    if (missing.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('加入缺少的欄位'),
        content: Text(
          '會在 schema.yml 的景點欄位加入：\n'
          '${missing.map((f) => '・${f.label}（${f.type.name}）').join('\n')}\n\n'
          '只新增、放在「備註」之前，不動你改過的內容；加入前會先備份 schema.yml，'
          '既有的景點筆記不用改。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const Key('schema-add-missing-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('加入'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final backup = await ref
          .read(schemaActionsProvider)
          .addMissingPlaceFields();
      ref.invalidate(missingPlaceFieldsProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(backup == null ? '沒有需要加入的欄位' : '已加入，原檔備份在 $backup'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('無法加入欄位：$e')));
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
                            missingFields:
                                ref.watch(missingPlaceFieldsProvider).value ??
                                const [],
                            onAddMissing: () => _addMissingFields(context, ref),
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
                    _SubHeading(AppLocalizations.of(context).languageHeading),
                    const LanguagePicker(),
                    const Divider(height: 28),
                    const _SubHeading('時間軸大小'),
                    Text(
                      '單日頁時間軸每小時的高度，會記住上次的選擇。單日頁右上角的「⋮」也能切換。',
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
                _SettingsSection(title: 'AI 協作', children: [_AiTiles()]),
                _SettingsSection(
                  title: '進階',
                  children: [
                    ListTile(
                      key: const Key('open-vault-browser'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.notes_outlined),
                      title: const Text('筆記瀏覽'),
                      subtitle: const Text('瀏覽旅途資料夾裡的檔案，查看或複製原始 Markdown'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const VaultBrowserScreen(),
                        ),
                      ),
                    ),
                    _DiagnosticsTile(),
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

/// 和 AI 一起改行程：把規則貼給 AI 一次，之後 AI 會給連結要資料
class _AiTiles extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final copied = ref.watch(aiGuideCopiedProvider).value;
    final outdated =
        schema != null &&
        copied != null &&
        copied != aiVersion(buildAiGuide(schema));
    return Column(
      children: [
        ListTile(
          key: const Key('ai-guide'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.auto_awesome_outlined),
          title: const Text('給 AI 的規則'),
          subtitle: Text(
            copied == null
                ? '貼進 Claude 專案的指示，設定一次就好'
                : outdated
                ? '規則有更新，請重新複製'
                : '已複製過，目前是最新的',
            style: outdated
                ? TextStyle(color: Theme.of(context).colorScheme.error)
                : null,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AiProvideScreen.open(context, const [AiGuideRequest()]),
        ),
        ListTile(
          key: const Key('ai-index'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.list_alt_outlined),
          title: const Text('提供旅途總覽'),
          subtitle: const Text('有哪些天、清單與待選行程，附上連結讓 AI 自己選'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AiProvideScreen.open(context, const [AiIndex()]),
        ),
        ListTile(
          key: const Key('ai-paste'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.content_paste_go),
          title: const Text('貼上 AI 的修改'),
          subtitle: const Text('先在 AI 的對話裡複製回覆，看過差異再套用。用分享的也可以'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AiApplyScreen.openFromClipboard(context),
        ),
      ],
    );
  }
}

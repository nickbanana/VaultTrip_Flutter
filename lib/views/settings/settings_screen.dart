import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/app_update_provider.dart';
import 'package:vault_trip/providers/reminder_provider.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/widgets/settings/language_picker.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/theme/app_theme.dart';
import 'package:vault_trip/services/ai/ai_agent.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/widgets/settings/folder_onboarding.dart';
import 'package:vault_trip/widgets/settings/path_container.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';
import 'package:vault_trip/views/settings/shopping_rename_actions.dart';
import 'package:vault_trip/views/vault_browser/vault_browser_screen.dart';
import 'package:vault_trip/widgets/settings/schema_status_card.dart';
import 'package:vault_trip/widgets/update/update_prompt.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 待辦提醒的開關。開啟時請求通知權限，沒授予就維持關閉並說明；
/// 開啟後引導使用者允許精確鬧鐘、關掉電池最佳化，提醒才準時。
class _ReminderTile extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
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
          title: Text(l10n.reminderTitle),
          subtitle: Text(l10n.reminderBody),
          value: enabled,
          onChanged: (value) async {
            final messenger = ScaffoldMessenger.of(context);
            final ok = await ref
                .read(reminderControllerProvider)
                .setEnabled(value);
            if (value && !ok) {
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.reminderNoPermission)),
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
              title: Text(l10n.reminderExactOffTitle),
              subtitle: Text(l10n.reminderExactOffBody),
              trailing: TextButton(
                key: const Key('reminders-exact-button'),
                onPressed: backend.requestExactAlarms,
                child: Text(l10n.reminderGoEnable),
              ),
            ),
          ListTile(
            key: const Key('reminders-battery-tile'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.battery_saver_outlined),
            title: Text(l10n.reminderBatteryTitle),
            subtitle: Text(l10n.reminderBatteryBody),
            trailing: TextButton(
              key: const Key('reminders-battery-button'),
              onPressed: backend.openBatterySettings,
              child: Text(l10n.reminderGoSettings),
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
    final l10n = AppLocalizations.of(context);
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
          subtitle: Text(l10n.diagLogBody),
          value: flags.log,
          onChanged: notifier.setLog,
        ),
        SwitchListTile(
          key: const Key('diagnostics-perf-switch'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.diagPerfTitle),
          subtitle: Text(l10n.diagPerfBody),
          value: flags.perf || flags.log,
          onChanged: flags.log ? null : notifier.setPerf,
        ),
        const SizedBox(height: 4),
        Text(l10n.diagNote, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('diagnostics-share-button'),
              icon: const Icon(Icons.ios_share),
              label: Text(l10n.diagShare),
              onPressed: () async {
                final text = await ref.read(diagnosticsLogProvider).read();
                if (text.isEmpty) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.diagEmpty)),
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
              label: Text(l10n.diagClear),
              onPressed: () async {
                await ref.read(diagnosticsLogProvider).clear();
                messenger.showSnackBar(
                  SnackBar(content: Text(l10n.diagCleared)),
                );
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
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref
          .read(schemaActionsProvider)
          .createFolderSchema();
      messenger.showSnackBar(
        SnackBar(
          content: Text(created ? l10n.schemaCreated : l10n.schemaExists),
        ),
      );
    } catch (e) {
      recordError(e);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.schemaCreateFailed(e))),
      );
    }
  }

  /// 預覽要補的欄位，確認後備份 schema.yml 再寫入
  Future<void> _addMissingFields(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final missing = ref.read(missingPlaceFieldsProvider).value ?? const [];
    if (missing.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.addFieldsTitle),
        content: Text(
          l10n.addFieldsBody(
            missing.map((f) => '・${f.label}（${f.type.name}）').join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const Key('schema-add-missing-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.commonAdd),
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
          content: Text(
            backup == null ? l10n.addFieldsNone : l10n.addFieldsDone(backup),
          ),
        ),
      );
    } catch (e) {
      recordError(e);
      messenger.showSnackBar(SnackBar(content: Text(l10n.addFieldsFailed(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final settingsState = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    return settingsState.when(
      data: (settingsState) {
        return Scaffold(
          appBar: AppBar(title: Text(l10n.settingsTitle)),
          body: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ListView(
              children: [
                _SettingsSection(
                  title: l10n.settingsTripData,
                  children: [
                    _SubHeading(l10n.settingsVaultFolder),
                    PathContainer(
                      path: settingsState.vaultPath == null
                          ? null
                          : vaultLocationLabel(settingsState.vaultPath!),
                    ),
                    ref
                        .watch(vaultAccessProvider)
                        .maybeWhen(
                          data: (access) => switch (access) {
                            VaultAccess.lost => _AccessNotice(l10n.accessLost),
                            VaultAccess.legacyPath => _AccessNotice(
                              l10n.accessLegacy,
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
                          label: Text(l10n.welcomePickFolder),
                          onPressed: () =>
                              pickFolderWithOnboarding(context, ref),
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                          label: Text(
                            l10n.settingsClearPath,
                            style: TextStyle(color: Colors.red),
                          ),
                          onPressed: () {
                            settingsNotifier.clearVaultPath();
                          },
                        ),
                      ],
                    ),
                    const Divider(height: 28),
                    _SubHeading(l10n.settingsSchemaHeading),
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
                          error: (e, s) =>
                              Text(l10n.settingsSchemaLoadFailed(e)),
                        ),
                  ],
                ),
                _SettingsSection(
                  title: l10n.settingsDisplay,
                  children: [
                    _SubHeading(l10n.settingsAppearance),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final mode in AppThemeMode.values)
                          ChoiceChip(
                            label: Text(switch (mode) {
                              AppThemeMode.system => l10n.themeSystem,
                              AppThemeMode.light => l10n.themeLight,
                              AppThemeMode.dark => l10n.themeDark,
                              AppThemeMode.amoled => l10n.themeAmoled,
                            }),
                            selected: ref.watch(themeProvider) == mode,
                            onSelected: (_) =>
                                ref.read(themeProvider.notifier).select(mode),
                          ),
                      ],
                    ),
                    const Divider(height: 28),
                    _SubHeading(l10n.languageHeading),
                    const LanguagePicker(),
                    const Divider(height: 28),
                    _SubHeading(l10n.settingsTimelineSize),
                    Text(
                      l10n.settingsTimelineBody,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (i, level) in timelineZoomLevels.indexed)
                          ChoiceChip(
                            key: Key('timeline-zoom-$i'),
                            label: Text(
                              level.label(AppLocalizations.of(context)),
                            ),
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
                  _SettingsSection(
                    title: l10n.settingsReminders,
                    children: [_ReminderTile()],
                  ),
                if (ref.watch(appUpdateBackendProvider).supported)
                  _SettingsSection(
                    title: l10n.settingsUpdate,
                    children: [
                      Text(
                        l10n.settingsUpdateBody,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          key: const Key('check-update-button'),
                          icon: const Icon(Icons.system_update),
                          label: Text(l10n.settingsCheckUpdate),
                          onPressed: () => checkForAppUpdate(
                            ref,
                            ScaffoldMessenger.of(context),
                            manual: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                _SettingsSection(
                  title: l10n.settingsAi,
                  children: [_AiTiles()],
                ),
                _SettingsSection(
                  title: l10n.settingsAdvanced,
                  children: [
                    ListTile(
                      key: const Key('open-vault-browser'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.notes_outlined),
                      title: Text(l10n.settingsBrowseNotes),
                      subtitle: Text(l10n.settingsBrowseNotesBody),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const VaultBrowserScreen(),
                        ),
                      ),
                    ),
                    ListTile(
                      key: const Key('shopping-rename'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.drive_file_rename_outline),
                      title: Text(l10n.shoppingRenameTitle),
                      subtitle: Text(l10n.shoppingRenameBody),
                      onTap: () => ShoppingRenameActions(ref).run(context),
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
  _AccessNotice(this.message);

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
    final l10n = AppLocalizations.of(context);
    final schema = ref.watch(activeSchemaProvider);
    final agent = ref.watch(aiAgentProvider).value ?? AiAgent.claude;
    final copied = ref.watch(aiGuideCopiedProvider).value?[agent];
    final outdated =
        schema != null &&
        copied != null &&
        copied != aiVersion(buildAiGuide(schema, agent: agent));
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.smart_toy_outlined),
          title: Text(l10n.aiAgentTitle),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final a in AiAgent.values)
                  ChoiceChip(
                    key: Key('ai-agent-${a.storageValue}'),
                    label: Text(a.label),
                    selected: agent == a,
                    onSelected: (_) =>
                        ref.read(aiAgentProvider.notifier).select(a),
                  ),
              ],
            ),
          ),
        ),
        ListTile(
          key: const Key('ai-guide'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.auto_awesome_outlined),
          title: Text(l10n.aiGuideTitle),
          subtitle: Text(
            copied == null
                ? l10n.aiGuideFirst
                : outdated
                ? l10n.aiGuideOutdated
                : l10n.aiGuideCurrent,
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
          title: Text(l10n.aiIndexTitle),
          subtitle: Text(l10n.aiIndexBody),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AiProvideScreen.open(context, const [AiIndex()]),
        ),
        ListTile(
          key: const Key('ai-paste'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.content_paste_go),
          title: Text(l10n.aiPasteTitle),
          subtitle: Text(l10n.aiPasteBody),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AiApplyScreen.openFromClipboard(context),
        ),
      ],
    );
  }
}

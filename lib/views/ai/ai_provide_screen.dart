import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/file_saver_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/ai/ai_agent.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 超過幾個字就建議分享成檔案
const int _longText = 10000;

/// 把 AI 要的旅途資料給它看過再複製或分享。連結只會開這個畫面，不會自動送出。
class AiProvideScreen extends ConsumerStatefulWidget {
  static const routeName = 'ai-provide';

  final AiLink link;
  const AiProvideScreen({super.key, required this.link});

  static Route<void> route(AiLink link) => MaterialPageRoute<void>(
    settings: const RouteSettings(name: routeName),
    builder: (_) => AiProvideScreen(link: link),
  );

  /// App 裡的入口：直接給請求
  static Future<void> open(BuildContext context, List<AiRequest> requests) =>
      Navigator.of(
        context,
        rootNavigator: true,
      ).push(route((requests: requests, unknown: const [])));

  @override
  ConsumerState<AiProvideScreen> createState() => _AiProvideScreenState();
}

class _AiProvideScreenState extends ConsumerState<AiProvideScreen> {
  // 不記住：每次都從預設（隱藏）開始
  var _options = const AiExportOptions();

  /// 這一頁選的 AI；沒選就用設定的預設。只影響這一頁，不改預設
  AiAgent? _picked;

  /// 出現過訂房代碼、委託人的開關就一直留著（沒有時停用）。關掉「附上…」後
  /// 它要是消失，下面的開關會往上跳，再按一次就按到別的。
  var _showCodes = false, _showClients = false;

  /// 送出過；送出後離開過 app
  var _sent = false, _away = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _away = true;
        _closeIfDone();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  bool get _wantsGuide => widget.link.requests.contains(const AiGuideRequest());

  late final List<AiRequest> _dataRequests = [
    for (final r in widget.link.requests)
      if (r is! AiGuideRequest) r,
  ];

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value;
    if (settings != null && (settings.vaultPath ?? '').isEmpty) {
      return _scaffold(
        CenteredMessage(AppLocalizations.of(context).shareChooseFolderFirst),
      );
    }
    final data = ref.watch(aiVaultDataProvider);
    final vault = data.value;
    if (vault == null) {
      // 筆記讀不出來時會自動重試，那段時間 data 還是載入中，所以直接看筆記的狀態
      final error = data.error ?? ref.watch(parsedNotesProvider).error;
      return _scaffold(
        error != null
            ? CenteredMessage(
                AppLocalizations.of(context).shareReadFailed(error),
              )
            : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text(AppLocalizations.of(context).aiProvideLoading),
                  ],
                ),
              ),
      );
    }

    final agent = _picked ?? ref.watch(aiAgentProvider).value ?? AiAgent.claude;
    final guide = _wantsGuide ? buildAiGuide(vault.schema, agent: agent) : null;
    final export = _dataRequests.isEmpty
        ? null
        : buildAiExport(
            data: vault,
            requests: _dataRequests,
            options: _options,
            reminder: aiReminder(agent: agent),
          );
    final text = [?guide, ?export?.text].join('\n\n');
    return _scaffold(
      _content(export, text, agent),
      // 重新讀取時手上可能是舊內容，先不能送出
      bottom: _buttons(text, agent, guide: guide, ready: !data.isLoading),
    );
  }

  Widget _scaffold(Widget body, {Widget? bottom}) => Scaffold(
    appBar: AppBar(
      title: Text(AppLocalizations.of(context).exportMenuAi),
      actions: [
        IconButton(
          key: const Key('ai-paste'),
          tooltip: AppLocalizations.of(context).aiPasteTitle,
          icon: const Icon(Icons.content_paste_go),
          onPressed: () =>
              AiApplyScreen.openFromClipboard(context, replace: true),
        ),
      ],
    ),
    body: body,
    bottomNavigationBar: bottom,
  );

  Widget _content(AiExport? export, String text, AiAgent agent) {
    final theme = Theme.of(context);
    final problems = [
      for (final u in widget.link.unknown)
        AppLocalizations.of(context).aiLinkUnknown(u),
      for (final m in export?.missing ?? const <String>[])
        AppLocalizations.of(context).aiLinkMissing(m),
    ];
    final wantsDays = _dataRequests.any((r) => r is AiDays);
    final codes = export?.bookingCodes ?? 0, clients = export?.clients ?? 0;
    _showCodes |= codes > 0;
    _showClients |= clients > 0;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SegmentedButton<AiAgent>(
            key: const Key('ai-agent-picker'),
            showSelectedIcon: false,
            segments: [
              for (final a in AiAgent.values)
                ButtonSegment(value: a, label: Text(a.label), tooltip: a.label),
            ],
            selected: {agent},
            onSelectionChanged: (v) => setState(() => _picked = v.first),
          ),
        ),
        ListTile(
          title: Text(
            [
              if (_wantsGuide) AppLocalizations.of(context).aiGuideTitle,
              ...?export?.titles,
            ].join(AppLocalizations.of(context).listSeparator),
          ),
          subtitle: Text(
            AppLocalizations.of(context).aiProvideCharCount(text.length),
          ),
        ),
        if (problems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              problems.join('\n'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (_showCodes)
          SwitchListTile(
            title: Text(AppLocalizations.of(context).aiProvideHideCodes(codes)),
            value: _options.hideBookingCodes,
            onChanged: codes == 0
                ? null
                : (v) => setState(
                    () => _options = _options.copyWith(hideBookingCodes: v),
                  ),
          ),
        if (_showClients)
          SwitchListTile(
            title: Text(
              AppLocalizations.of(context).aiProvideHideClients(clients),
            ),
            value: _options.hideClients,
            onChanged: clients == 0
                ? null
                : (v) => setState(
                    () => _options = _options.copyWith(hideClients: v),
                  ),
          ),
        if (wantsDays)
          SwitchListTile(
            title: Text(
              AppLocalizations.of(context).aiProvideStayFlightTransport,
            ),
            value: _options.includeDayInfo,
            onChanged: (v) =>
                setState(() => _options = _options.copyWith(includeDayInfo: v)),
          ),
        if (wantsDays)
          SwitchListTile(
            title: Text(AppLocalizations.of(context).aiProvidePlaceDetails),
            value: _options.includePlaceRefs,
            onChanged: (v) => setState(
              () => _options = _options.copyWith(includePlaceRefs: v),
            ),
          ),
        if (export != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              AppLocalizations.of(context).aiProvideHideCodesNote,
              style: theme.textTheme.bodySmall,
            ),
          ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SelectableText(text, key: const Key('ai-preview')),
        ),
      ],
    );
  }

  Widget _buttons(
    String text,
    AiAgent agent, {
    String? guide,
    required bool ready,
  }) {
    final long = text.length > _longText;
    // 三個按鈕並排，窄螢幕要省下左右的空白
    final style = FilledButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    Widget button(
      String key,
      IconData icon,
      String label,
      Future<bool> Function() send, {
      required bool primary,
    }) {
      final onPressed = ready ? () => _send(send, guide, agent) : null;
      final child = Text(label, textAlign: TextAlign.center);
      return Expanded(
        child: primary
            ? FilledButton.icon(
                key: Key(key),
                style: style,
                icon: Icon(icon),
                label: child,
                onPressed: onPressed,
              )
            : FilledButton.tonalIcon(
                key: Key(key),
                style: style,
                icon: Icon(icon),
                label: child,
                onPressed: onPressed,
              ),
      );
    }

    final sharer = ref.read(noteSharerProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!agent.canShareToConversation)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  AppLocalizations.of(
                    context,
                  ).aiProvideOtherAgentNote(agent.label),
                ),
              ),
            if (long)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(AppLocalizations.of(context).aiProvideLongUseFile),
              ),
            Row(
              children: [
                button(
                  'ai-copy',
                  Icons.copy,
                  AppLocalizations.of(context).commonCopy,
                  () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final l10n = AppLocalizations.of(context);
                    await Clipboard.setData(ClipboardData(text: text));
                    messenger.showMessage(l10n.aiProvideCopiedPaste);
                    return true;
                  },
                  primary: !long,
                ),
                const SizedBox(width: 8),
                button(
                  'ai-share',
                  Icons.share,
                  AppLocalizations.of(context).viewerShare,
                  () => sharer.shareText(
                    text,
                    title: AppLocalizations.of(context).aiShareSubject,
                  ),
                  primary: false,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                button(
                  'ai-file',
                  Icons.description_outlined,
                  AppLocalizations.of(context).aiProvideShareFile,
                  // Gemini 的分享只收 text/plain；用 text/markdown 選單裡不會有它
                  () => sharer.shareBytes(
                    utf8.encode(text),
                    fileName: aiFileName(widget.link.requests),
                    mimeType: 'text/plain',
                  ),
                  primary: long,
                ),
                const SizedBox(width: 8),
                button(
                  'ai-download',
                  Icons.download,
                  AppLocalizations.of(context).aiProvideDownloadFile,
                  () => _download(text),
                  primary: false,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 存到「下載」資料夾，使用者再到 AI 的 app 附上；存好就算送出
  Future<bool> _download(String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final name = aiFileName(widget.link.requests);
    try {
      await ref.read(fileSaverProvider)(name, utf8.encode(text));
      messenger.showMessage(l10n.aiProvideDownloaded(name));
      return true;
    } catch (e) {
      recordError(e);
      messenger.showMessage(l10n.aiProvideDownloadFailed(e));
      return false;
    }
  }

  Future<void> _send(
    Future<bool> Function() send,
    String? guide,
    AiAgent agent,
  ) async {
    // 之前切出去過不算，要送出之後才離開
    _away = false;
    if (!await send() || !mounted) return;
    _sent = true;
    if (guide != null) {
      await ref
          .read(aiGuideCopiedProvider.notifier)
          .markCopied(guide, agent: agent);
    }
    _closeIfDone();
  }

  /// 送出後離開過 app，這頁就用完了：從返回路徑拿掉，回來時看到原本的畫面。
  /// 分享的結果有時回到 app 才收到，所以離開時和送出後都要檢查。
  void _closeIfDone() {
    if (!_sent || !_away || !mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || route.isFirst || !route.isActive) return;
    Navigator.of(context).removeRoute(route);
  }
}

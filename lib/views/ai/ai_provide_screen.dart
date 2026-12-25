import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/views/ai/ai_apply_screen.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/widgets/common/messages.dart';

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

  bool get _wantsGuide => widget.link.requests.contains(const AiGuideRequest());

  late final List<AiRequest> _dataRequests = [
    for (final r in widget.link.requests)
      if (r is! AiGuideRequest) r,
  ];

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).value;
    if (settings != null && (settings.vaultPath ?? '').isEmpty) {
      return _scaffold(const CenteredMessage('請先選擇旅途資料夾'));
    }
    final data = ref.watch(aiVaultDataProvider);
    final vault = data.value;
    if (vault == null) {
      // 筆記讀不出來時會自動重試，那段時間 data 還是載入中，所以直接看筆記的狀態
      final error = data.error ?? ref.watch(parsedNotesProvider).error;
      return _scaffold(
        error != null
            ? CenteredMessage('無法讀取筆記：$error')
            : const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('讀取中…'),
                  ],
                ),
              ),
      );
    }

    final guide = _wantsGuide ? buildAiGuide(vault.schema) : null;
    final export = _dataRequests.isEmpty
        ? null
        : buildAiExport(
            data: vault,
            requests: _dataRequests,
            options: _options,
            reminder: aiReminder(),
          );
    final text = [?guide, ?export?.text].join('\n\n');
    return _scaffold(
      _content(export, text),
      // 重新讀取時手上可能是舊內容，先不能送出
      bottom: _buttons(text, guide: guide, ready: !data.isLoading),
    );
  }

  Widget _scaffold(Widget body, {Widget? bottom}) => Scaffold(
    appBar: AppBar(
      title: const Text('提供給 AI'),
      actions: [
        IconButton(
          key: const Key('ai-paste'),
          tooltip: '貼上 AI 的修改',
          icon: const Icon(Icons.content_paste_go),
          onPressed: () => AiApplyScreen.openFromClipboard(context),
        ),
      ],
    ),
    body: body,
    bottomNavigationBar: bottom,
  );

  Widget _content(AiExport? export, String text) {
    final theme = Theme.of(context);
    final problems = [
      for (final u in widget.link.unknown) '看不懂：$u',
      for (final m in export?.missing ?? const <String>[]) '找不到：$m',
    ];
    final wantsDays = _dataRequests.any((r) => r is AiDays);
    return ListView(
      children: [
        ListTile(
          title: Text(
            [if (_wantsGuide) '給 AI 的規則', ...?export?.titles].join('、'),
          ),
          subtitle: Text('${text.length} 字'),
        ),
        if (problems.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              problems.join('\n'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (export != null && export.bookingCodes > 0)
          SwitchListTile(
            title: Text('隱藏訂房代碼（${export.bookingCodes} 處）'),
            value: _options.hideBookingCodes,
            onChanged: (v) => setState(
              () => _options = _options.copyWith(hideBookingCodes: v),
            ),
          ),
        if (export != null && export.clients > 0)
          SwitchListTile(
            title: Text('隱藏委託人（${export.clients} 處）'),
            value: _options.hideClients,
            onChanged: (v) =>
                setState(() => _options = _options.copyWith(hideClients: v)),
          ),
        if (wantsDays)
          SwitchListTile(
            title: const Text('附上當天的住宿、航班與交通'),
            value: _options.includeDayInfo,
            onChanged: (v) =>
                setState(() => _options = _options.copyWith(includeDayInfo: v)),
          ),
        if (wantsDays)
          SwitchListTile(
            title: const Text('附上引用景點的地址與備註'),
            value: _options.includePlaceRefs,
            onChanged: (v) => setState(
              () => _options = _options.copyWith(includePlaceRefs: v),
            ),
          ),
        if (export != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              '只會隱藏有寫欄位名稱的代碼，寫在其他文字裡的不會，送出前請看一下。送出後由對方的 app 處理。',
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

  Widget _buttons(String text, {String? guide, required bool ready}) =>
      SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('ai-copy'),
                  icon: const Icon(Icons.copy),
                  label: const Text('複製'),
                  onPressed: !ready
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await Clipboard.setData(ClipboardData(text: text));
                          messenger.showMessage('已複製，回到 AI 貼上');
                          await _markGuide(guide);
                        },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  key: const Key('ai-share'),
                  icon: const Icon(Icons.share),
                  label: const Text('分享'),
                  onPressed: !ready
                      ? null
                      : () async {
                          await ref
                              .read(noteSharerProvider)
                              .shareText(text, title: '旅途資料');
                          await _markGuide(guide);
                        },
                ),
              ),
            ],
          ),
        ),
      );

  Future<void> _markGuide(String? guide) async {
    if (guide == null || !mounted) return;
    await ref.read(aiGuideCopiedProvider.notifier).markCopied(guide);
  }
}

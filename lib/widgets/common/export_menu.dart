import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 標題列的「匯出」選單：匯出、提供給 AI。標題列放不下兩個按鈕，所以收在一起。
class ExportMenu extends StatelessWidget {
  final String exportLabel;
  final VoidCallback onExport;

  /// 「提供給 AI」要帶的資料；null 就不顯示（例如沒有日期的單日）
  final AiRequest? aiRequest;

  const ExportMenu({
    super.key,
    required this.exportLabel,
    required this.onExport,
    this.aiRequest,
  });

  @override
  Widget build(BuildContext context) {
    final request = aiRequest;
    return PopupMenuButton<VoidCallback>(
      tooltip: AppLocalizations.of(context).exportMenuTooltip,
      icon: const Icon(Icons.ios_share),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: onExport,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.ios_share),
            title: Text(exportLabel),
          ),
        ),
        if (request != null)
          PopupMenuItem(
            value: () => AiProvideScreen.open(context, [request]),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.auto_awesome_outlined),
              title: Text(AppLocalizations.of(context).exportMenuAi),
            ),
          ),
      ],
    );
  }
}

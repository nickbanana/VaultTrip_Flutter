// markdown_widget 還在用舊的 Material，見 [LegacyMaterial]
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:markdown_widget/markdown_widget.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/external_link.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 顯示筆記的 Markdown 一律要套用的設定（用 [base] 的樣式）：
/// 遠端圖片點了才載入、連結只開允許的協定。
///
/// 筆記可能有貼進來的別人的內容。自動載入圖片等於一打開筆記就連到對方的網站，
/// 網址裡還可能帶著筆記的內容（例如訂房代碼）。
List<WidgetConfig> safeContentConfigs(
  BuildContext context,
  MarkdownConfig base,
) => [
  ImgConfig(
    builder: (url, attributes) =>
        _NoteImage(key: ValueKey(url), url: url, alt: attributes['alt'] ?? ''),
  ),
  LinkConfig(
    style: base.a.style,
    onTap: (url) async {
      final messenger = ScaffoldMessenger.of(context);
      if (await openExternalLink(url)) return;
      final uri = Uri.tryParse(url);
      messenger.showMessage(
        uri != null && isAllowedExternalLink(uri)
            ? activeL10n.linkOpenFailed(url)
            : activeL10n.linkUnsupported(url),
      );
    },
  ),
];

/// markdown_widget 把連結裡的圖片包在舊版的 `InkWell`，上層要有舊版的 `Material`，
/// 否則會顯示成錯誤方塊。等它遷移到 material_ui 後，和 `legacyMaterialBridge` 一起移除。
class LegacyMaterial extends StatelessWidget {
  final Widget child;
  const LegacyMaterial({super.key, required this.child});

  @override
  Widget build(BuildContext context) => legacy.Material(
    type: legacy.MaterialType.transparency,
    // 不改變原本的文字樣式
    textStyle: DefaultTextStyle.of(context).style,
    child: child,
  );
}

class _NoteImage extends StatefulWidget {
  final String url;
  final String alt;
  const _NoteImage({super.key, required this.url, required this.alt});

  @override
  State<_NoteImage> createState() => _NoteImageState();
}

class _NoteImageState extends State<_NoteImage> {
  bool _load = false;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(widget.url);
    final name = widget.alt.trim().isEmpty
        ? AppLocalizations.of(context).markdownImage
        : widget.alt.trim();
    // 筆記資料夾裡的圖片還不支援顯示，只寫名稱
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return _label(context, Icons.image_not_supported_outlined, name);
    }
    if (_load) {
      return Image.network(
        widget.url,
        errorBuilder: (context, _, _) => _label(
          context,
          Icons.broken_image_outlined,
          AppLocalizations.of(context).imageLoadFailed(name),
        ),
      );
    }
    return InkWell(
      onTap: () => setState(() => _load = true),
      child: _label(
        context,
        Icons.image_outlined,
        AppLocalizations.of(context).imageTapToLoad(name, uri.host),
      ),
    );
  }

  Widget _label(BuildContext context, IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text, style: TextStyle(color: color)),
        ),
      ],
    );
  }
}

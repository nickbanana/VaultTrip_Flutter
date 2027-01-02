import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/external_link.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/widgets/common/app_image.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 卡片上的一筆代購：品名、數量、委託人，後面可接地點 [placeName]；
/// 有參考圖片時前面放縮圖，點了開全螢幕；有參考網址就多一個連結按鈕（多個時開第一個，和代購清單一樣）
class ShoppingLine extends StatelessWidget {
  final ShoppingItem item;
  final String? placeName;

  /// 項目所在的筆記，找圖片用
  final String sourcePath;

  const ShoppingLine({
    super.key,
    required this.item,
    required this.sourcePath,
    this.placeName,
  });

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    if (!await openExternalLink(url)) {
      messenger.showMessage(l10n.openFailed(url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = item.urls.firstOrNull;
    return Row(
      children: [
        if (item.images.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 2, bottom: 2),
            child: ImageThumbnail(
              key: Key('shopping-line-thumb-${item.name}'),
              title: item.name,
              size: 40,
              images: [
                for (final link in item.images)
                  VaultAppImage(link, sourcePath: sourcePath),
              ],
            ),
          ),
        Expanded(
          child: Text(
            [
              item.name,
              if (item.quantity != 1) '×${item.quantity}',
              if (item.client != null) '（${item.client}）',
              if (placeName != null) '・$placeName',
            ].join(' '),
          ),
        ),
        if (url != null)
          IconButton(
            key: Key('shopping-line-link-${item.name}'),
            tooltip: url,
            icon: const Icon(Icons.link),
            onPressed: () => _open(context, url),
          ),
      ],
    );
  }
}

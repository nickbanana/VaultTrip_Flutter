import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/external_link.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 卡片上的一筆代購：品名、數量、委託人，後面可接地點 [placeName]；
/// 有參考網址就多一個連結按鈕（多個時開第一個，和代購清單一樣）
class ShoppingLine extends StatelessWidget {
  final ShoppingItem item;
  final String? placeName;

  const ShoppingLine({super.key, required this.item, this.placeName});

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

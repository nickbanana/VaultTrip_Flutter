import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 選待選行程的資料夾（從旅途既有的資料夾裡選一個）；取消回傳 null。
Future<String?> showWishlistFolderSheet(
  BuildContext context, {
  required List<String> directories,
  required String? current,
}) => showModalBottomSheet<String>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(AppLocalizations.of(context).wishFolderTitle),
            subtitle: Text(AppLocalizations.of(context).wishFolderHelp),
          ),
          if (directories.isEmpty)
            ListTile(
              key: Key('wishlist-no-folders'),
              title: Text(AppLocalizations.of(context).wishFolderNone),
            ),
          for (final d in directories)
            ListTile(
              key: Key('wishlist-folder-$d'),
              leading: Icon(
                d == current ? Icons.folder : Icons.folder_outlined,
              ),
              title: Text(d),
              onTap: () => Navigator.of(context).pop(d),
            ),
        ],
      ),
    ),
  ),
);

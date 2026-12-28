import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/search/search_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 底部導覽的首頁、行程導覽、景點導覽共用的搜尋 FAB：點一下開全域搜尋。
class SearchFab extends StatelessWidget {
  const SearchFab({super.key});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      key: const Key('open-search'),
      heroTag: null,
      tooltip: AppLocalizations.of(context).searchFabLabel,
      onPressed: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const SearchScreen())),
      child: const Icon(Icons.search),
    );
  }
}

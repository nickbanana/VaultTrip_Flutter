import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/search/search_screen.dart';

/// 搜尋 FAB 展開後的一個小按鈕
class SearchFabAction {
  final Key? key;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const SearchFabAction({
    this.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
}

/// 底部導覽三個主頁（首頁、行程導覽、景點導覽）共用的搜尋 FAB。
///
/// 點一下直接開全域搜尋；長按往上展開其他常用功能。
/// [actions] 由近到遠排列：第一個最靠近搜尋鈕。沒有 [actions] 時長按不做事。
class SearchFab extends StatefulWidget {
  final List<SearchFabAction> actions;

  const SearchFab({super.key, this.actions = const []});

  @override
  State<SearchFab> createState() => _SearchFabState();
}

class _SearchFabState extends State<SearchFab> {
  bool _open = false;

  void _openSearch() {
    setState(() => _open = false);
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const SearchScreen()));
  }

  void _run(SearchFabAction action) {
    setState(() => _open = false);
    action.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_open)
          for (final action in widget.actions.reversed) ...[
            FloatingActionButton.extended(
              key: action.key,
              heroTag: null,
              icon: Icon(action.icon),
              label: Text(action.label),
              onPressed: () => _run(action),
            ),
            const SizedBox(height: 12),
          ],
        // 不用 FAB 的 tooltip：它自己吃掉長按，會讓長按展開失效
        Semantics(
          label: '搜尋',
          container: true,
          child: GestureDetector(
            onLongPress: widget.actions.isEmpty
                ? null
                : () => setState(() => _open = !_open),
            child: FloatingActionButton(
              key: const Key('open-search'),
              heroTag: null,
              onPressed: _open
                  ? () => setState(() => _open = false)
                  : _openSearch,
              child: Icon(_open ? Icons.close : Icons.search),
            ),
          ),
        ),
      ],
    );
  }
}

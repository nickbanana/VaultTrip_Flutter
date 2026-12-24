import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';

/// 詳情頁右上角「⋮」：查看這份筆記的原始 Markdown（開筆記檢視頁，那裡可以複製與分享）。
class ViewSourceMenu extends StatelessWidget {
  final String filePath;

  const ViewSourceMenu({super.key, required this.filePath});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<void>(
      key: const Key('view-source-menu'),
      tooltip: '更多動作',
      itemBuilder: (_) => [
        PopupMenuItem<void>(
          key: const Key('view-source'),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NoteViewerScreen(filePath: filePath),
            ),
          ),
          child: const Text('查看原始檔'),
        ),
      ],
    );
  }
}

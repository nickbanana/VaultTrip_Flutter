import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 把筆記分享出去（Android 的分享面板）。測試用假的取代。
abstract class NoteSharer {
  /// 以純文字分享：貼到聊天或別的 app 時保留 markdown 原文（標題、清單、核取方塊的符號都在）
  Future<void> shareText(String markdown, {required String title});

  /// 以 `.md` 檔分享（檔名取 [fileName]）
  Future<void> shareFile(String markdown, {required String fileName});

  /// 以二進位檔分享（例如 PDF）
  Future<void> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  });
}

/// 分享用的內容：換行統一成 `\n`（CRLF 筆記貼出去不會多出奇怪的空行）
String markdownForShare(String content) => content.replaceAll('\r\n', '\n');

class SharePlusNoteSharer implements NoteSharer {
  const SharePlusNoteSharer();

  @override
  Future<void> shareText(String markdown, {required String title}) => SharePlus
      .instance
      .share(ShareParams(text: markdownForShare(markdown), subject: title));

  @override
  Future<void> shareFile(String markdown, {required String fileName}) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(markdownForShare(markdown));
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/markdown')],
        subject: fileName,
      ),
    );
  }

  @override
  Future<void> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: fileName,
      ),
    );
  }
}

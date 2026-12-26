import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 把筆記分享出去（Android 的分享面板）。測試用假的取代。
/// 都回傳有沒有選對象；關掉分享面板是 false。
abstract class NoteSharer {
  /// 以純文字分享：貼到聊天或別的 app 時保留 markdown 原文（標題、清單、核取方塊的符號都在）
  Future<bool> shareText(String markdown, {required String title});

  /// 以 `.md` 檔分享（檔名取 [fileName]）
  Future<bool> shareFile(String markdown, {required String fileName});

  /// 以二進位檔分享（例如 PDF）
  Future<bool> shareBytes(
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
  Future<bool> shareText(String markdown, {required String title}) =>
      _share(ShareParams(text: markdownForShare(markdown), subject: title));

  Future<bool> _share(ShareParams params) async {
    final result = await SharePlus.instance.share(params);
    return result.status != ShareResultStatus.dismissed;
  }

  @override
  Future<bool> shareFile(String markdown, {required String fileName}) =>
      shareBytes(
        utf8.encode(markdownForShare(markdown)),
        fileName: fileName,
        mimeType: 'text/markdown',
      );

  @override
  Future<bool> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes);
    return _share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: fileName,
      ),
    );
  }
}

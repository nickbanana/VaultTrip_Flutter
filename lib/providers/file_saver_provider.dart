import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/share/share_channel.dart';

/// 把檔案存到手機的「下載」資料夾；失敗時丟例外。測試用假的取代。
typedef FileSaver =
    Future<void> Function(String fileName, List<int> bytes, {String mimeType});

final fileSaverProvider = Provider<FileSaver>(
  (ref) => ShareChannel.saveToDownloads,
);

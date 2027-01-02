import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 超過這個大小的圖片不載入：整份要放進記憶體，太大 App 會被系統關掉。
/// App 自己存的只有幾百 KB，這是防從電腦放進來的原始檔。
const int maxVaultImageBytes = 30 * 1024 * 1024;

/// 旅途資料夾裡的一張圖片。用檔案的路徑、修改時間與大小辨識：捲走再捲回來是同一張，
/// 不會在圖片快取裡越積越多；檔案換了就是另一張。原始內容解碼完就不留。
@immutable
class VaultFileImage extends ImageProvider<VaultFileImage> {
  final VaultStorage storage;
  final String path;
  final int? modifiedMs;
  final int? size;

  const VaultFileImage(
    this.storage,
    this.path, {
    required this.modifiedMs,
    required this.size,
  });

  @override
  Future<VaultFileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    VaultFileImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(decode),
    scale: 1,
    debugLabel: path,
  );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final Uint8List bytes = await storage.readBytes(path);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) =>
      other is VaultFileImage &&
      identical(other.storage, storage) &&
      other.path == path &&
      other.modifiedMs == modifiedMs &&
      other.size == size;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(storage), path, modifiedMs, size);
}

/// 旅途資料夾裡某張圖片（路徑相對於資料夾）；太大時是 error。
/// 只看這個檔案的修改時間與大小：別的檔案變動不重讀，這張換了（例如同步）才重讀。
final vaultImageProvider = FutureProvider.autoDispose
    .family<ImageProvider, String>((ref, path) async {
      final (modifiedMs, size) = await ref.watch(
        allVaultEntriesProvider.selectAsync((entries) {
          final entry = entries.where((e) => e.path == path).firstOrNull;
          return (entry?.modifiedMs, entry?.size);
        }),
      );
      if (size != null && size > maxVaultImageBytes) {
        throw VaultStorageException(path, '圖片太大：$size');
      }
      return VaultFileImage(
        await ref.watch(vaultStorageProvider.future),
        path,
        modifiedMs: modifiedMs,
        size: size,
      );
    }, retry: (_, _) => null);

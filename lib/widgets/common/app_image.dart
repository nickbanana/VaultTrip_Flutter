import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/providers/vault_image_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/views/common/image_viewer_screen.dart';

/// 要顯示的圖片從哪裡來
sealed class AppImage {
  const AppImage();
}

/// 旅途資料夾裡的圖片：筆記裡寫的連結路徑 [link]，[sourcePath] 是那份筆記
class VaultAppImage extends AppImage {
  final String link;
  final String? sourcePath;
  const VaultAppImage(this.link, {this.sourcePath});
}

/// 剛選好、還沒存檔的圖片
class MemoryAppImage extends AppImage {
  final Uint8List bytes;
  const MemoryAppImage(this.bytes);
}

/// 顯示一張圖。載入中留空；找不到或讀不出來顯示破圖圖示，[showName] 時加上檔名。
class AppImageView extends ConsumerWidget {
  final AppImage image;
  final BoxFit fit;

  /// 解碼後長寬都不超過這麼多像素（不放大），省記憶體
  final int maxPixels;
  final bool showName;

  const AppImageView({
    super.key,
    required this.image,
    this.fit = BoxFit.contain,
    this.maxPixels = 3000,
    this.showName = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (image) {
      case MemoryAppImage(:final bytes):
        return _decoded(MemoryImage(bytes), '');
      case VaultAppImage(:final link, :final sourcePath):
        final name = link.substring(link.lastIndexOf('/') + 1);
        final index = ref.watch(wikiLinkIndexProvider).value;
        if (index == null) return const SizedBox.shrink();
        final path = index.resolve(link, sourcePath: sourcePath);
        if (path == null) return _Broken(name: showName ? name : null);
        return ref
            .watch(vaultImageProvider(path))
            .when(
              data: (source) => _decoded(source, name),
              loading: SizedBox.shrink,
              error: (_, _) => _Broken(name: showName ? name : null),
            );
    }
  }

  Widget _decoded(ImageProvider source, String name) => Image(
    image: ResizeImage(
      source,
      width: maxPixels,
      height: maxPixels,
      policy: ResizeImagePolicy.fit,
    ),
    fit: fit,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) => _Broken(name: showName ? name : null),
  );
}

class _Broken extends StatelessWidget {
  final String? name;
  const _Broken({required this.name});

  @override
  Widget build(BuildContext context) {
    const icon = Icon(
      Icons.broken_image_outlined,
      key: Key('image-broken'),
      color: Colors.grey,
    );
    final name = this.name;
    if (name == null) return const Center(child: icon);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            AppLocalizations.of(context).imageNotFound(name),
            style: const TextStyle(color: Colors.grey),
          ),
        ),
      ],
    );
  }
}

/// 方形縮圖：顯示 [images] 的第 [initial] 張，點了從那張開全螢幕。
/// 有多張而且 [showCount] 時，右下角顯示張數。
class ImageThumbnail extends StatelessWidget {
  final List<AppImage> images;

  /// 全螢幕的標題（品名）
  final String title;
  final double size;
  final int initial;
  final bool showCount;

  const ImageThumbnail({
    super.key,
    required this.images,
    required this.title,
    this.size = 48,
    this.initial = 0,
    this.showCount = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: AppLocalizations.of(context).imageOpenFull,
      child: InkWell(
        onTap: () => openImageViewer(
          context,
          title: title,
          images: images,
          initial: initial,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Container(
            width: size,
            height: size,
            color: colors.surfaceContainerHighest,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppImageView(
                  image: images[initial],
                  fit: BoxFit.cover,
                  // 裁切成方形，短邊也要夠清楚，所以多留一倍
                  maxPixels: (size * 2 * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                ),
                if (showCount && images.length > 1)
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      color: Colors.black54,
                      child: Text(
                        '${images.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

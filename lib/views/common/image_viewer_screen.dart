import 'package:flutter/gestures.dart' show DeviceGestureSettings;
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/widgets/common/app_image.dart';

/// 全螢幕看圖：左右滑換張、雙指放大。[initial] 是先顯示第幾張（從 0 起）。
Future<void> openImageViewer(
  BuildContext context, {
  required String title,
  required List<AppImage> images,
  int initial = 0,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => _ImageViewerScreen(title, images, initial),
  ),
);

class _ImageViewerScreen extends StatefulWidget {
  final String title;
  final List<AppImage> images;
  final int initial;
  const _ImageViewerScreen(this.title, this.images, this.initial);

  @override
  State<_ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<_ImageViewerScreen> {
  late final _pages = PageController(initialPage: widget.initial);
  final _zoom = TransformationController();
  late int _index = widget.initial;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _zoom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.images.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          if (count > 1)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                AppLocalizations.of(
                  context,
                ).imageViewerCount(_index + 1, count),
                style: const TextStyle(color: Colors.white),
              ),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        // 放大時拖動是移動圖片，不換張
        physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
        itemCount: count,
        onPageChanged: (i) {
          _zoom.value = Matrix4.identity();
          setState(() => _index = i);
        },
        itemBuilder: (context, i) => MediaQuery(
          // 沒放大時，單指拖動一律留給換張：滑得快的時候，第一下移動就超過
          // 縮放手勢的門檻，會被它搶走而不換張。雙指縮放用另一個門檻，不受影響。
          data: MediaQuery.of(context).copyWith(
            gestureSettings: _zoomed
                ? null
                : const DeviceGestureSettings(touchSlop: 100000),
          ),
          child: InteractiveViewer(
            // 滑動途中會同時有兩頁，只有目前這頁接縮放
            transformationController: i == _index ? _zoom : null,
            panEnabled: _zoomed,
            maxScale: 5,
            child: SizedBox.expand(
              child: AppImageView(image: widget.images[i], showName: true),
            ),
          ),
        ),
      ),
    );
  }
}

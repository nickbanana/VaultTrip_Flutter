import 'package:flutter/gestures.dart'
    show Drag, PointerDeviceKind, VelocityTracker;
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

/// 手勢全部由最外層的 [InteractiveViewer] 接，再依手指數與是否放大決定做什麼。
/// 不讓 [PageView] 自己接拖動：兩邊搶同一個手勢時，兩指沒有同時移動就會變成
/// 換張而不能放大；換張的動畫還沒停時，頁面裡的元件也收不到觸控。
class _ImageViewerScreenState extends State<_ImageViewerScreen> {
  late final _pages = PageController(initialPage: widget.initial);
  final _zoom = TransformationController();
  late int _index = widget.initial;

  /// 單指換張進行中
  Drag? _paging;

  /// 自己算換張的速度：框架給的不含按下的那一刻，滑得極快、只有兩三個
  /// 移動事件時會算成 0
  VelocityTracker _speed = VelocityTracker.withKind(PointerDeviceKind.touch);

  void _track(Duration? time, Offset position) {
    if (time != null) _speed.addPosition(time, position);
  }

  bool get _zoomed => _zoom.value.getMaxScaleOnAxis() > 1.01;

  void _onStart(ScaleStartDetails d) {
    if (d.pointerCount != 1 || _zoomed) return;
    _speed = VelocityTracker.withKind(PointerDeviceKind.touch);
    _track(d.sourceTimeStamp, d.focalPoint);
    _paging = _pages.position.drag(
      DragStartDetails(globalPosition: d.focalPoint),
      () => _paging = null,
    );
  }

  void _onUpdate(ScaleUpdateDetails d) {
    _track(d.sourceTimeStamp, d.focalPoint);
    final dx = d.focalPointDelta.dx;
    _paging?.update(
      DragUpdateDetails(
        globalPosition: d.focalPoint,
        delta: Offset(dx, 0),
        primaryDelta: dx,
      ),
    );
  }

  /// 手指數改變時也會呼叫（再以新的手指數開始），這時 `pointerCount` 不是 0
  void _onEnd(ScaleEndDetails d) {
    final v = _speed.getVelocity().pixelsPerSecond;
    // 放上第二指、或主要是上下滑，都不算甩到下一張，只依目前位置歸位
    final dx = d.pointerCount == 0 && v.dx.abs() > v.dy.abs() ? v.dx : 0.0;
    _paging?.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(dx, 0)),
        primaryVelocity: dx,
      ),
    );
    _paging = null;
  }

  @override
  void dispose() {
    _paging?.cancel();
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
      body: InteractiveViewer(
        transformationController: _zoom,
        maxScale: 5,
        onInteractionStart: _onStart,
        onInteractionUpdate: _onUpdate,
        onInteractionEnd: _onEnd,
        child: PageView.builder(
          controller: _pages,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: count,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => SizedBox.expand(
            child: AppImageView(image: widget.images[i], showName: true),
          ),
        ),
      ),
    );
  }
}

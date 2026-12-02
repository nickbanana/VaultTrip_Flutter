import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

/// 表格放不下時，單欄最多佔用的寬度，超過的文字會換行
const tableColumnWidthLimit = 200.0;

/// 與 [IntrinsicColumnWidth] 相同，但表格放不下時，比 [limit] 寬的欄位會縮到
/// [limit] 並換行，其餘欄位不壓縮。
///
/// 連續的中文不含空白，Flutter 會把整串當成欄位的最小寬度，
/// 不設限的話一段長文字就會讓該欄變得極寬。
class LimitedColumnWidth extends IntrinsicColumnWidth {
  final double limit;

  const LimitedColumnWidth([this.limit = tableColumnWidthLimit]);

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      math.min(super.maxIntrinsicWidth(cells, containerWidth), limit);
}

/// 放不下時可左右捲動的表格；放得下時與直接顯示 [child] 相同
class ScrollableTable extends StatefulWidget {
  final Widget child;

  const ScrollableTable({super.key, required this.child});

  @override
  State<ScrollableTable> createState() => _ScrollableTableState();
}

class _ScrollableTableState extends State<ScrollableTable> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      // 捲軸預設會避開系統導覽列，在頁面中間的表格上會壓到文字
      builder: (context, constraints) => MediaQuery.removePadding(
        context: context,
        removeLeft: true,
        removeTop: true,
        removeRight: true,
        removeBottom: true,
        child: Scrollbar(
          controller: _controller,
          // 常駐顯示，讓人看得出表格可以捲動；不需捲動時不會出現
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            child: _TableFit(
              viewportWidth: constraints.maxWidth,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 以可視寬度排版 [child]，但不小於它的最小寬度
class _TableFit extends SingleChildRenderObjectWidget {
  final double viewportWidth;

  const _TableFit({required this.viewportWidth, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTableFit(viewportWidth);

  @override
  void updateRenderObject(BuildContext context, _RenderTableFit renderObject) {
    renderObject.viewportWidth = viewportWidth;
  }
}

class _RenderTableFit extends RenderProxyBox {
  /// 需要捲動時，表格下方留給捲軸的空間
  static const _scrollbarGap = 10.0;

  _RenderTableFit(this._viewportWidth);

  double _viewportWidth;
  set viewportWidth(double value) {
    if (value == _viewportWidth) return;
    _viewportWidth = value;
    markNeedsLayout();
  }

  Size _layout(Size Function(RenderBox child, BoxConstraints) layoutChild) {
    final minWidth = child!.getMinIntrinsicWidth(double.infinity);
    final overflows = minWidth > _viewportWidth;
    final size = layoutChild(
      child!,
      BoxConstraints(maxWidth: overflows ? minWidth : _viewportWidth),
    );
    return overflows ? Size(size.width, size.height + _scrollbarGap) : size;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _layout(ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() => size = _layout(ChildLayoutHelper.layoutChild);
}

import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';

/// 小工具圖片的邏輯尺寸；小工具用 [widgetImagePixelRatio] 倍渲染成圖片
const Size widgetImageSize = Size(320, 120);
const double widgetImagePixelRatio = 3;

/// 桌面小工具上顯示的卡片：今天的下一個行程。
/// 會被 `HomeWidget.renderFlutterWidget` 畫成圖片，所以沒有 Theme、MediaQuery，
/// 顏色與字型都在這裡明確指定。行高也要寫死：不寫的話由手機的中文字型決定，
/// 名稱兩行時會比卡片高，最下面的時間被切掉。
class NextItemCard extends StatelessWidget {
  final WidgetFrame frame;

  const NextItemCard({super.key, required this.frame});

  static const _background = Color(0xFFFFFBFE);
  static const _primary = Color(0xFF6750A4);
  static const _onSurface = Color(0xFF1C1B1F);
  static const _onSurfaceVariant = Color(0xFF49454F);

  @override
  Widget build(BuildContext context) {
    final time = frame.timeLabel;
    return SizedBox.fromSize(
      size: widgetImageSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _background,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: _onSurface,
              decoration: TextDecoration.none,
              fontWeight: FontWeight.normal,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  frame.header,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    color: _primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  frame.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    height: 1.25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (time != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    time,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.3,
                      color: _onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

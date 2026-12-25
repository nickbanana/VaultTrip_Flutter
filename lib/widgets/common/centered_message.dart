import 'package:material_ui/material_ui.dart';

/// 佔滿畫面、置中的說明文字（沒有資料、發生錯誤）
class CenteredMessage extends StatelessWidget {
  final String text;
  final double padding;
  const CenteredMessage(this.text, {super.key, this.padding = 24});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all(padding),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

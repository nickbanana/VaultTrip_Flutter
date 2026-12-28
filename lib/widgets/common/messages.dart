import 'package:material_ui/material_ui.dart';

/// 主畫面五個分頁共用的訊息區（`MainPage` 建立）：提示顯示在分頁的頁面裡，
/// 在底部導覽列上面，右下角的按鈕會讓開。整頁的畫面與面板用最外層的。
final tabMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// 關掉整頁的畫面，再顯示 [message]。回到分頁時用分頁的訊息區，
/// 底下還有別的整頁畫面或面板時用最外層的。
void popWithMessage<T>(BuildContext context, String message, [T? result]) {
  final navigator = Navigator.of(context);
  final outer = ScaffoldMessenger.of(context);
  navigator.pop(result);
  (navigator.canPop() ? outer : tabMessengerKey.currentState ?? outer)
      .showMessage(message);
}

extension ShowMessage on ScaffoldMessengerState {
  /// 顯示 [message]，換掉目前的訊息（不排隊）
  void showMessage(String message) => this
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

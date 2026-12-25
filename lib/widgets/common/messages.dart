import 'package:material_ui/material_ui.dart';

extension ShowMessage on ScaffoldMessengerState {
  /// 顯示 [message]，換掉目前的訊息（不排隊）
  void showMessage(String message) => this
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

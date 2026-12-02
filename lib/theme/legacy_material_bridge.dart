import 'package:material_ui/material_ui.dart';

/// 給 [MaterialApp.builder] 用：markdown_widget 仍使用 package:flutter/material.dart，
/// 需要橋接主題與語系。等它遷移到 material_ui 後移除。
Widget legacyMaterialBridge(BuildContext context, Widget? child) {
  // 過渡用 API，markdown_widget 遷移後移除
  // ignore: deprecated_member_use
  return MaterialUiCompatibilityBridge(child: child!);
}

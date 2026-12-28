import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 問使用者要不要做一件事；按 [confirmLabel] 回傳 true，取消或點外面關掉都是 false。
/// [filled] 為 true 時確認鈕用實心樣式（建議使用者選它的時候）。
Future<bool> confirmDialog(
  BuildContext context, {
  String? title,
  String? message,
  String? cancelLabel,
  required String confirmLabel,
  Key? cancelKey,
  Key? confirmKey,
  bool filled = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) {
      void confirm() => Navigator.pop(dialog, true);
      return AlertDialog(
        title: title == null ? null : Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(
            key: cancelKey,
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(
              cancelLabel ?? AppLocalizations.of(dialog).commonCancel,
            ),
          ),
          if (filled)
            FilledButton(
              key: confirmKey,
              onPressed: confirm,
              child: Text(confirmLabel),
            )
          else
            TextButton(
              key: confirmKey,
              onPressed: confirm,
              child: Text(confirmLabel),
            ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

/// 有修改還沒存就要離開時的確認
Future<bool> confirmDiscardDialog(BuildContext context) => confirmDialog(
  context,
  title: AppLocalizations.of(context).discardTitle,
  cancelLabel: AppLocalizations.of(context).discardKeepEditing,
  confirmLabel: AppLocalizations.of(context).discardConfirm,
);

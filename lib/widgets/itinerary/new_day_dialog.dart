import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 新的一天要放哪裡：[existing] 是加進既有的筆記，null 是建立新檔案；取消回傳 null。
/// [newPath] 是新檔案的位置（給人看），[ownFile] 是預設要不要建立新檔案，
/// [notes] 依建議的順序排，第一份是預設。
Future<({ItineraryNote? existing})?> showNewDayDialog(
  BuildContext context, {
  required String dateLabel,
  required String newPath,
  required bool ownFile,
  required List<ItineraryNote> notes,
}) => showDialog<({ItineraryNote? existing})>(
  context: context,
  builder: (_) => _NewDayDialog(
    dateLabel: dateLabel,
    newPath: newPath,
    ownFile: ownFile,
    notes: notes,
  ),
);

class _NewDayDialog extends StatefulWidget {
  final String dateLabel;
  final String newPath;
  final bool ownFile;
  final List<ItineraryNote> notes;

  const _NewDayDialog({
    required this.dateLabel,
    required this.newPath,
    required this.ownFile,
    required this.notes,
  });

  @override
  State<_NewDayDialog> createState() => _NewDayDialogState();
}

class _NewDayDialogState extends State<_NewDayDialog> {
  /// 選的筆記路徑；空字串是建立新檔案
  late String _choice = widget.ownFile || widget.notes.isEmpty
      ? ''
      : widget.notes.first.filePath;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(AppLocalizations.of(context).newDayTitle(widget.dateLabel)),
    contentPadding: const EdgeInsets.symmetric(vertical: 12),
    content: SizedBox(
      width: double.maxFinite,
      child: RadioGroup<String>(
        groupValue: _choice,
        onChanged: (v) => setState(() => _choice = v!),
        child: ListView(
          shrinkWrap: true,
          children: [
            RadioListTile<String>(
              key: const Key('new-day-own-file'),
              value: '',
              title: Text(AppLocalizations.of(context).newDayCreateFile),
              subtitle: Text(widget.newPath),
            ),
            for (final n in widget.notes)
              RadioListTile<String>(
                key: Key('new-day-into-${n.filePath}'),
                value: n.filePath,
                title: Text(AppLocalizations.of(context).newDayAddTo(n.title)),
                subtitle: Text(n.filePath),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(AppLocalizations.of(context).commonCancel),
      ),
      FilledButton(
        key: const Key('new-day-confirm'),
        onPressed: () => Navigator.pop(context, (
          existing: widget.notes
              .where((n) => n.filePath == _choice)
              .firstOrNull,
        )),
        child: Text(AppLocalizations.of(context).commonNew),
      ),
    ],
  );
}

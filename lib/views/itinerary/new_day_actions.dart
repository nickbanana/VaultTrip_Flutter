import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart'
    show availableNotePath;
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/storage/new_note.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, reportEditError;
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/widgets/itinerary/new_day_dialog.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

/// 行程導覽的「新增一天」：選日期、選放哪裡，建好直接開那天的單日頁。
/// 那天已經有了就只是打開它。
Future<void> addDayFromList(
  BuildContext context,
  WidgetRef ref,
  List<ItineraryNote> notes,
  VaultSchema schema,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  if (schema.dayItem.dateKeys == null) {
    messenger.showMessage(noDayDateMessage);
    return;
  }
  final days = collectCalendarDays(notes, schema);
  final picked = await showDatePicker(
    context: context,
    initialDate: nextDayDate(
      [for (final d in days) d.items![d.index!]],
      DateTime.now(),
      schema.dayItem,
    ),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
    helpText: AppLocalizations.of(context).dayNewWhich,
  );
  if (picked == null || !context.mounted) return;
  final date = DateUtils.dateOnly(picked);

  Future<void> open(CalendarDay day) => openDayScreen(
    context,
    note: day.note,
    section: day.section!,
    index: day.index!,
  );
  final existing = days.where((d) => d.date == date).firstOrNull;
  if (existing != null) {
    messenger.showMessage(
      AppLocalizations.of(
        context,
      ).dayAlreadyExists('${date.month}/${date.day}'),
    );
    await open(existing);
    return;
  }

  final nearest = nearestItinerary(notes, schema, date);
  final folder = folderForItinerary(schema, nearest);
  final choice = await showNewDayDialog(
    context,
    dateLabel: shortDateWithWeekday(AppLocalizations.of(context), date),
    newPath: availableNotePath(
      folder: folder,
      stem: itineraryStem(date),
      existingFiles: ref.read(allVaultFilesProvider).value ?? const [],
    ),
    ownFile: newDayGetsOwnFile(notes),
    notes: [
      ?nearest,
      for (final n in notes)
        if (n.filePath != nearest?.filePath) n,
    ],
  );
  if (choice == null) return;
  try {
    final storage = await ref.read(vaultStorageProvider.future);
    var path = choice.existing?.filePath;
    if (path == null) {
      path = await createItineraryForDay(
        storage: storage,
        schema: schema,
        folder: folder,
        date: date,
      );
    } else {
      await addDay(storage: storage, path: path, schema: schema, date: date);
    }
    await reloadParsedNotes(ref);
    final updated = ref.read(parsedNotesProvider).value?.notes ?? const [];
    final added = collectCalendarDays(
      updated.whereType<ItineraryNote>(),
      schema,
    ).where((d) => d.note.filePath == path && d.date == date).firstOrNull;
    if (added != null && context.mounted) await open(added);
  } catch (e) {
    await reportEditError(ref, messenger, e, l10n.dayAddFailed);
  }
}

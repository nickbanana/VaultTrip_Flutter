import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/widgets/itinerary/wishlist_folder_sheet.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

const String _newChoice = '__new__';

/// 退回待選面板的選擇結果
@immutable
class WishlistReturnPick {
  /// 選既有檔案時是它的相對路徑；建立新檔案時為 null
  final String? existingPath;

  /// 要補到既有檔案最後的說明行；不補或建新檔時為空
  final List<String> details;

  /// 目標待選資料夾（建新檔用）
  final String folder;

  const WishlistReturnPick({
    required this.existingPath,
    required this.details,
    required this.folder,
  });
}

/// 退回待選面板：選退回既有檔案或建立新檔案、要不要補說明、可換待選資料夾；取消回傳 null。
Future<WishlistReturnPick?> showWishlistReturnSheet(
  BuildContext context, {
  required UnitSummary summary,
  required DateTime? date,
  required DayBody body,
  required int blockIndex,
  required List<String> unitLines,
  required String sourcePath,
  required String stem,
}) => showModalBottomSheet<WishlistReturnPick>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _WishlistReturnSheet(
    summary: summary,
    date: date,
    body: body,
    blockIndex: blockIndex,
    unitLines: unitLines,
    sourcePath: sourcePath,
    stem: stem,
  ),
);

class _WishlistReturnSheet extends ConsumerStatefulWidget {
  final UnitSummary summary;
  final DateTime? date;
  final DayBody body;
  final int blockIndex;
  final List<String> unitLines;
  final String sourcePath;
  final String stem;

  const _WishlistReturnSheet({
    required this.summary,
    required this.date,
    required this.body,
    required this.blockIndex,
    required this.unitLines,
    required this.sourcePath,
    required this.stem,
  });

  @override
  ConsumerState<_WishlistReturnSheet> createState() =>
      _WishlistReturnSheetState();
}

class _WishlistReturnSheetState extends ConsumerState<_WishlistReturnSheet> {
  String? _choice;
  bool _includeDetails = true;
  bool _submitted = false;

  String? _originText() {
    final l10n = AppLocalizations.of(context);
    final d = widget.date;
    final t = widget.summary.time;
    final date = d == null ? null : shortDateWithWeekday(l10n, d);
    final time = t == null ? null : formatTimeRange(t);
    final origin = date != null && time != null
        ? l10n.dateThenTime(date, time)
        : date ?? time;
    return origin == null ? null : l10n.originalLabel(origin);
  }

  Future<void> _pickFolder(String current) async {
    final dirs = ref.read(vaultDirectoriesProvider).value ?? const <String>[];
    final chosen = await showWishlistFolderSheet(
      context,
      directories: dirs,
      current: current,
    );
    if (chosen == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      await saveWishlistFolder(ref, chosen);
    } catch (e) {
      recordError(e);
      messenger.showMessage(l10n.wishChangeFailed(e));
      return;
    }
    if (!mounted) return;
    setState(() {
      _choice = null;
      _includeDetails = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = widget.summary;
    final folder =
        ref.watch(effectiveWishlistFolderProvider) ?? defaultWishlistFolder;
    final trips = ref.watch(wishlistProvider);
    final files = ref.watch(allVaultFilesProvider).value ?? const <String>[];
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final schema = ref.watch(activeSchemaProvider);
    final linkIndex = ref.watch(wikiLinkIndexProvider).value;

    final places = (schema == null || notes == null || linkIndex == null)
        ? const <PlaceCandidate>[]
        : collectPlaceCandidates(
            notes: notes,
            schema: schema,
            index: linkIndex,
          );
    final found = linkIndex == null
        ? (trips: const <WishlistTrip>[], linked: false)
        : findReturnTrips(
            body: widget.body,
            index: widget.blockIndex,
            trips: trips,
            places: places,
            linkIndex: linkIndex,
            sourcePath: widget.sourcePath,
          );

    final newPath = availableNotePath(
      folder: folder,
      stem: widget.stem,
      existingFiles: files,
    );

    final validPaths = {for (final t in found.trips) t.note.filePath};
    final String activeChoice;
    if (found.linked && found.trips.isNotEmpty) {
      activeChoice = found.trips.first.note.filePath;
    } else if (_choice == _newChoice) {
      activeChoice = _newChoice;
    } else if (_choice != null && validPaths.contains(_choice)) {
      activeChoice = _choice!;
    } else {
      activeChoice = found.trips.isNotEmpty
          ? found.trips.first.note.filePath
          : _newChoice;
    }

    final selectedTrip = activeChoice == _newChoice
        ? null
        : found.trips.where((t) => t.note.filePath == activeChoice).firstOrNull;
    final details = selectedTrip == null
        ? const <String>[]
        : returnDetails(widget.unitLines, existing: selectedTrip);
    final origin = _originText();

    void confirm() {
      if (_submitted) return;
      setState(() => _submitted = true);
      Navigator.of(context).pop(
        WishlistReturnPick(
          existingPath: selectedTrip?.note.filePath,
          details: selectedTrip != null && _includeDetails ? details : const [],
          folder: folder,
        ),
      );
    }

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Column(
        children: [
          ListTile(
            title: Text(
              AppLocalizations.of(context).wishReturnTitle(summary.title),
            ),
            subtitle: origin == null ? null : Text(origin),
            trailing: TextButton.icon(
              key: const Key('return-pick-folder'),
              onPressed: () => _pickFolder(folder),
              icon: const Icon(Icons.folder_open, size: 18),
              label: Text(AppLocalizations.of(context).wishChangeFolder),
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                RadioGroup<String>(
                  groupValue: activeChoice,
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _choice = v;
                      _includeDetails = true;
                    });
                  },
                  child: Column(
                    children: [
                      for (final trip in found.trips)
                        RadioListTile<String>(
                          key: Key('return-existing-${trip.title}'),
                          dense: true,
                          value: trip.note.filePath,
                          title: Text(
                            AppLocalizations.of(
                              context,
                            ).wishReturnExisting(trip.note.filePath),
                          ),
                        ),
                      if (!found.linked)
                        RadioListTile<String>(
                          key: const Key('return-new'),
                          dense: true,
                          value: _newChoice,
                          title: Text(
                            AppLocalizations.of(
                              context,
                            ).wishReturnNewFile(newPath),
                          ),
                        ),
                    ],
                  ),
                ),
                if (selectedTrip != null && details.isNotEmpty) ...[
                  CheckboxListTile(
                    key: const Key('return-details'),
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _includeDetails,
                    title: Text(
                      AppLocalizations.of(
                        context,
                      ).wishReturnAppendNotes(details.length),
                    ),
                    onChanged: (v) =>
                        setState(() => _includeDetails = v ?? true),
                  ),
                  if (!_includeDetails)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: Text(
                        AppLocalizations.of(
                          context,
                        ).wishReturnNotesDeleted(details.length),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                ],
                if (summary.expenseCount > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Text(
                      AppLocalizations.of(
                        context,
                      ).wishReturnExpenses(summary.expenseCount),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                if (summary.departure != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                    child: Text(
                      AppLocalizations.of(context).wishReturnLeaveDeleted,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('return-confirm'),
                  onPressed: _submitted ? null : confirm,
                  child: Text(AppLocalizations.of(context).returnToWishlist),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

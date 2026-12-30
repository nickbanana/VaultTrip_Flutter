import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/views/ai/ai_provide_screen.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart'
    show defaultWishlistFolder;
import 'package:vault_trip/views/itinerary/new_wish_screen.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';
import 'package:vault_trip/widgets/itinerary/wishlist_folder_sheet.dart';
import 'package:vault_trip/widgets/itinerary/wishlist_schedule_sheet.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

void openWishlist(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const WishlistScreen()));
}

/// 待選行程：待選資料夾裡還沒排的行程，依區域（景點清單）分組，可以排進某天
class WishlistScreen extends ConsumerStatefulWidget {
  const WishlistScreen({super.key});

  @override
  ConsumerState<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends ConsumerState<WishlistScreen> {
  bool _onlyUnscheduled = true;

  Future<void> _pickFolder() async {
    final dirs = ref.read(vaultDirectoriesProvider).value ?? const <String>[];
    final current = ref.read(effectiveWishlistFolderProvider);
    final chosen = await showWishlistFolderSheet(
      context,
      directories: dirs,
      current: current,
    );
    if (chosen == null) return;
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      await saveWishlistFolder(ref, chosen);
    } catch (e) {
      recordError(e);
      messenger.showMessage(l10n.wishChangeFailed(e));
    }
  }

  Future<void> _add() async {
    final path = await openNewWishScreen(context);
    if (path == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showMessage(AppLocalizations.of(context).wishAdded(path));
  }

  Future<void> _schedule(WishlistTrip trip) async {
    final pick = await showWishlistScheduleSheet(context, trip);
    if (pick == null || !mounted) return;
    final schema = ref.read(activeSchemaProvider);
    final index = ref.read(wikiLinkIndexProvider).value;
    if (schema == null || index == null) return;
    final day = pick.day;
    final actions = DayItemActions(
      ref: ref,
      note: day.note,
      section: day.section!,
      items: day.items!,
      index: day.index!,
      schema: schema,
    );
    final ok = await actions.addLinkToDay(
      context,
      wishlistTripWikilink(trip, index),
      children: [for (final p in pick.points) p.text],
    );
    if (!ok || !mounted) return;
    ScaffoldMessenger.of(context).showMessage(
      AppLocalizations.of(
        context,
      ).wishScheduled(trip.title, '${day.date.month}/${day.date.day}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final folder = ref.watch(effectiveWishlistFolderProvider);
    final trips = ref.watch(wishlistProvider);
    final loading =
        ref.watch(parsedNotesProvider).isLoading ||
        ref.watch(allVaultEntriesProvider).isLoading;
    final groups = groupWishlistByRegion(
      trips,
      onlyUnscheduled: _onlyUnscheduled,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).wishlistTitle),
        actions: [
          IconButton(
            key: const Key('wishlist-ai'),
            tooltip: AppLocalizations.of(context).exportMenuAi,
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: () =>
                AiProvideScreen.open(context, const [AiWishlist()]),
          ),
          IconButton(
            key: const Key('wishlist-pick-folder'),
            tooltip: AppLocalizations.of(context).wishChooseFolder,
            icon: const Icon(Icons.folder_open),
            onPressed: _pickFolder,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('wishlist-add'),
        icon: const Icon(Icons.add),
        label: Text(AppLocalizations.of(context).commonNew),
        onPressed: _add,
      ),
      body: Builder(
        builder: (context) {
          if (loading && trips.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (folder == null) {
            return _Empty(
              message: AppLocalizations.of(
                context,
              ).wishNoFolder(defaultWishlistFolder),
              onPick: _pickFolder,
            );
          }
          if (trips.isEmpty) {
            return _Empty(
              message: AppLocalizations.of(context).wishFolderEmpty(folder),
              onPick: _pickFolder,
            );
          }
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(parsedNotesProvider.notifier).updateNotes(),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FilterChip(
                      key: const Key('wishlist-only-unscheduled'),
                      label: Text(
                        AppLocalizations.of(context).wishOnlyUnscheduled,
                      ),
                      selected: _onlyUnscheduled,
                      onSelected: (v) => setState(() => _onlyUnscheduled = v),
                    ),
                  ),
                ),
                if (groups.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      AppLocalizations.of(context).wishAllScheduled,
                      key: Key('wishlist-all-scheduled'),
                    ),
                  ),
                for (final entry in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(
                      '${entry.key}（${entry.value.length}）',
                      key: Key('wishlist-region-${entry.key}'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  for (final trip in entry.value)
                    _TripCard(
                      trip: trip,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              NoteViewerScreen(filePath: trip.note.filePath),
                        ),
                      ),
                      onSchedule: () => _schedule(trip),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final String message;
  final VoidCallback onPick;
  const _Empty({required this.message, required this.onPick});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            key: const Key('wishlist-empty'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('wishlist-empty-pick'),
            icon: const Icon(Icons.folder_open),
            label: Text(AppLocalizations.of(context).wishChooseFolder),
            onPressed: onPick,
          ),
        ],
      ),
    ),
  );
}

class _TripCard extends StatelessWidget {
  final WishlistTrip trip;
  final VoidCallback onOpen;
  final VoidCallback onSchedule;
  const _TripCard({
    required this.trip,
    required this.onOpen,
    required this.onSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final dates = trip.scheduledDates
        .map((d) => '${d.month}/${d.day}')
        .join('、');
    final parts = [
      if (trip.points.isNotEmpty)
        AppLocalizations.of(context).wishPointCount(trip.points.length),
      if (trip.scheduled) AppLocalizations.of(context).wishScheduledOn(dates),
    ];
    return Card(
      key: Key('wishlist-trip-${trip.title}'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        onTap: onOpen,
        title: Text(trip.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (parts.isNotEmpty) Text(parts.join('・')),
            if (trip.points.isNotEmpty)
              Text(
                trip.points.map((p) => p.name).join('、'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        trailing: TextButton(
          key: Key('wishlist-schedule-${trip.title}'),
          onPressed: onSchedule,
          child: Text(AppLocalizations.of(context).wishScheduleToDay),
        ),
      ),
    );
  }
}

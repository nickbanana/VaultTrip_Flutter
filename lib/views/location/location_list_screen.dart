import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/search/search_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/views/location/missing_coordinates_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';

class LocationListScreen extends ConsumerStatefulWidget {
  const LocationListScreen({super.key});

  @override
  ConsumerState<LocationListScreen> createState() => _LocationListScreenState();
}

class _LocationListScreenState extends ConsumerState<LocationListScreen> {
  bool _onlyMissing = false;

  @override
  Widget build(BuildContext context) {
    final parsedNotesAsync = ref.watch(parsedNotesProvider);
    final schema = ref.watch(activeSchemaProvider);
    final notes = parsedNotesAsync.value?.notes;
    final missing = schema == null || notes == null
        ? const <ListedPlace>[]
        : canWriteCoordinates(schema)
        ? placesMissingCoordinates(notes, schema)
        : const <ListedPlace>[];
    // 補完最後一個後，篩選還停在「沒座標」就退回全部
    final showMissing = _onlyMissing && missing.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('景點導覽'),
        actions: [
          IconButton(
            key: const Key('open-search'),
            tooltip: '搜尋',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
            ),
          ),
        ],
      ),
      body: Builder(
        builder: (context) {
          return parsedNotesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            data: (states) {
              if (states.notes.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      '沒有找到景點筆記。\n請確保您的筆記符合景點清單模板的結構。',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              final locationNotes = states.notes
                  .whereType<LocationNote>()
                  .toList();
              locationNotes.sort(
                (a, b) =>
                    p.basename(a.filePath).compareTo(p.basename(b.filePath)),
              );
              return Column(
                children: [
                  if (missing.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              key: const Key('filter-all'),
                              label: const Text('全部'),
                              selected: !showMissing,
                              onSelected: (_) =>
                                  setState(() => _onlyMissing = false),
                            ),
                            ChoiceChip(
                              key: const Key('filter-noCoordinates'),
                              label: Text('沒座標 (${missing.length})'),
                              selected: showMissing,
                              onSelected: (_) =>
                                  setState(() => _onlyMissing = true),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (showMissing)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: TextButton.icon(
                          key: const Key('open-missing-coordinates'),
                          icon: const Icon(Icons.add_location_alt_outlined),
                          label: const Text('逐個補座標'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const MissingCoordinatesScreen(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () =>
                          ref.read(parsedNotesProvider.notifier).updateNotes(),
                      child: showMissing
                          ? _missingList(context, missing, locationNotes)
                          : _noteList(context, locationNotes),
                    ),
                  ),
                ],
              );
            },
            error: (e, s) => Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Text('發生錯誤：$e', textAlign: TextAlign.center),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _missingList(
    BuildContext context,
    List<ListedPlace> missing,
    List<LocationNote> locationNotes,
  ) {
    return ListView(
      key: const Key('missing-places-list'),
      children: [
        for (final place in missing)
          ListTile(
            key: Key('missing-place-${place.identity}'),
            leading: const Icon(Icons.location_off_outlined),
            title: Text(place.name),
            subtitle: Text('${place.noteTitle} · ${place.section}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LocationDetailScreen(
                  note: locationNotes.firstWhere(
                    (n) => n.filePath == place.filePath,
                  ),
                  focusName: place.name,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _noteList(BuildContext context, List<LocationNote> locationNotes) {
    return ListView.builder(
      itemCount: locationNotes.length,
      itemBuilder: (context, index) {
        final LocationNote note = locationNotes[index];
        final totalItemCount = note.data.values
            .whereType<List>()
            .map((l) => l.length)
            .fold(0, (a, b) => a + b);
        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ListTile(
            leading: const Icon(Icons.map, size: 32),
            title: Text(
              note.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('共 $totalItemCount 個景點'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              // 點擊後，導航到詳細頁面，並將整個 note 物件傳過去
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => LocationDetailScreen(note: note),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

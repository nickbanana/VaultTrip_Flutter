import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 開啟「引用景點」選擇器；選定景點回傳要插入的 wikilink，取消回傳 null。
/// [wholeLists] 為 true 時也可以選整份景點清單（代購只知道在哪一帶買）
Future<String?> showPlacePicker(
  BuildContext context, {
  bool wholeLists = false,
}) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => PlacePickerSheet(wholeLists: wholeLists),
  );
}

/// 列出旅途裡所有景點清單的景點，可搜尋；點選後以 wikilink 文字 pop
class PlacePickerSheet extends ConsumerStatefulWidget {
  final bool wholeLists;
  const PlacePickerSheet({super.key, this.wholeLists = false});

  @override
  ConsumerState<PlacePickerSheet> createState() => _PlacePickerSheetState();
}

class _PlacePickerSheetState extends ConsumerState<PlacePickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(parsedNotesProvider);
    final schema = ref.watch(activeSchemaProvider);
    final index = ref.watch(wikiLinkIndexProvider);

    final error = notes.error ?? index.error;
    final ready = notes.value != null && schema != null && index.value != null;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: AppLocalizations.of(context).placePickerSearch,
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: error != null
                ? Center(
                    child: Text(
                      AppLocalizations.of(context).placePickerLoadFailed(error),
                    ),
                  )
                : !ready
                ? const Center(child: CircularProgressIndicator())
                : _buildList(
                    collectPlaceCandidates(
                      notes: notes.value!.notes,
                      schema: schema,
                      index: index.value!,
                    ),
                    !widget.wholeLists
                        ? const []
                        : [
                            for (final n
                                in notes.value!.notes.whereType<LocationNote>())
                              (
                                name: p.basenameWithoutExtension(n.filePath),
                                link:
                                    '[[${shortestLinkpath(n.filePath, index.value!)}]]',
                              ),
                          ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    List<PlaceCandidate> all,
    List<({String name, String link})> lists,
  ) {
    if (all.isEmpty && lists.isEmpty) {
      return Center(child: Text(AppLocalizations.of(context).placePickerNone));
    }
    final shown = filterPlaceCandidates(all, _query);
    final query = _query.trim().toLowerCase();
    final shownLists = [
      for (final l in lists)
        if (l.name.toLowerCase().contains(query)) l,
    ];
    if (shown.isEmpty && shownLists.isEmpty) {
      return Center(
        child: Text(AppLocalizations.of(context).placePickerNoMatch),
      );
    }
    return ListView.builder(
      itemCount: shownLists.length + shown.length,
      itemBuilder: (context, i) {
        if (i < shownLists.length) {
          final list = shownLists[i];
          return ListTile(
            key: Key('place-list-${list.name}'),
            leading: const Icon(Icons.map_outlined),
            title: Text(
              AppLocalizations.of(context).placePickerWholeArea(list.name),
            ),
            subtitle: Text(AppLocalizations.of(context).placePickerListHint),
            onTap: () => Navigator.of(context).pop(list.link),
          );
        }
        final c = shown[i - shownLists.length];
        return ListTile(
          leading: const Icon(Icons.place_outlined),
          title: Text(c.name),
          subtitle: Text('${c.noteTitle} · ${c.section}'),
          onTap: () => Navigator.of(context).pop(c.wikilink),
        );
      },
    );
  }
}

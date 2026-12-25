import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';

/// 開啟「引用景點」選擇器；選定景點回傳要插入的 wikilink，取消回傳 null
Future<String?> showPlacePicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const PlacePickerSheet(),
  );
}

/// 列出旅途裡所有景點清單的景點，可搜尋；點選後以 wikilink 文字 pop
class PlacePickerSheet extends ConsumerStatefulWidget {
  const PlacePickerSheet({super.key});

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
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: '搜尋景點、區塊或清單',
                border: OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: error != null
                ? Center(child: Text('讀取景點失敗：$error'))
                : !ready
                ? const Center(child: CircularProgressIndicator())
                : _buildList(
                    collectPlaceCandidates(
                      notes: notes.value!.notes,
                      schema: schema,
                      index: index.value!,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<PlaceCandidate> all) {
    if (all.isEmpty) {
      return const Center(child: Text('旅途裡還沒有景點可以引用'));
    }
    final shown = filterPlaceCandidates(all, _query);
    if (shown.isEmpty) {
      return const Center(child: Text('沒有符合的景點'));
    }
    return ListView.builder(
      itemCount: shown.length,
      itemBuilder: (context, i) {
        final c = shown[i];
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

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/search_provider.dart';
import 'package:vault_trip/services/search/search_index.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/location/location_item_detail_screen.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 每組先顯示的筆數
const _collapsedCount = 5;

/// 全域搜尋：搜筆記標題、行程、景點、待辦與一般筆記全文，依種類分組
class SearchScreen extends ConsumerStatefulWidget {
  /// 輸入停頓多久才開始搜
  final Duration debounce;

  const SearchScreen({
    super.key,
    this.debounce = const Duration(milliseconds: 200),
  });

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _timer;
  String _query = '';
  final Set<SearchKind> _expanded = {};

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    // 輸入法組字中（注音、日文）先不搜，等字確定了再搜
    final composing = _controller.value.composing;
    if (composing.isValid && !composing.isCollapsed) return;
    final text = _controller.text;
    _timer?.cancel(); // 改回和目前一樣時，還沒執行的搜尋也要取消
    if (text == _query) return;
    _timer = Timer(widget.debounce, () {
      if (mounted) setState(() => _query = text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final index = ref.watch(searchIndexProvider);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context).searchHint,
            border: InputBorder.none,
          ),
        ),
        actions: [
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: AppLocalizations.of(context).searchClear,
                    onPressed: () {
                      _controller.clear();
                      setState(() => _query = '');
                    },
                  ),
          ),
        ],
      ),
      body: index.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) =>
            Center(child: Text(AppLocalizations.of(context).homeError(e))),
        data: (entries) => _results(context, entries),
      ),
    );
  }

  Widget _results(BuildContext context, List<SearchEntry> entries) {
    if (_query.trim().isEmpty) {
      return _Hint(AppLocalizations.of(context).searchPrompt);
    }
    final hits = searchEntries(entries, _query);
    if (hits.isEmpty) {
      return _Hint(AppLocalizations.of(context).searchNoResults);
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        for (final kind in SearchKind.values)
          ..._group(context, kind, [
            for (final h in hits)
              if (h.entry.kind == kind) h,
          ]),
      ],
    );
  }

  List<Widget> _group(
    BuildContext context,
    SearchKind kind,
    List<SearchHit> hits,
  ) {
    if (hits.isEmpty) return const [];
    final expanded = _expanded.contains(kind);
    final shown = expanded ? hits : hits.take(_collapsedCount).toList();
    final theme = Theme.of(context);
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(
          '${kind.label}（${hits.length}）',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
      for (final hit in shown)
        _HitTile(hit: hit, onTap: () => _open(context, hit)),
      if (hits.length > _collapsedCount)
        TextButton(
          onPressed: () => setState(() {
            expanded ? _expanded.remove(kind) : _expanded.add(kind);
          }),
          child: Text(
            expanded
                ? AppLocalizations.of(context).searchCollapse
                : AppLocalizations.of(context).searchShowAll(hits.length),
          ),
        ),
    ];
  }

  Future<void> _open(BuildContext context, SearchHit hit) async {
    final entry = hit.entry;
    final navigator = Navigator.of(context);
    final note = await ref.read(noteByPathProvider(entry.filePath).future);
    if (note == null || !navigator.mounted) return;
    final schema = ref.read(activeSchemaProvider);
    final target = entry.target;
    final route = switch ((target, note)) {
      (DayTarget t, ItineraryNote n) => MaterialPageRoute<void>(
        builder: (_) => DayScreen(note: n, section: t.section, index: t.index),
      ),
      (PlaceTarget t, LocationNote n) when schema != null => _placeRoute(
        n,
        t,
        schema.placeItem,
      ),
      (_, ItineraryNote n) => MaterialPageRoute<void>(
        builder: (_) => ItineraryDetailScreen(note: n),
      ),
      (_, LocationNote n) => MaterialPageRoute<void>(
        builder: (_) => LocationDetailScreen(note: n),
      ),
      _ => MaterialPageRoute<void>(
        builder: (_) => NoteViewerScreen(filePath: note.filePath),
      ),
    };
    await navigator.push(route);
  }

  Route<void> _placeRoute(LocationNote note, PlaceTarget t, ItemSchema schema) {
    final items = note.data[t.section];
    if (items is! List || t.index >= items.length) {
      return MaterialPageRoute<void>(
        builder: (_) => LocationDetailScreen(note: note),
      );
    }
    final data = items[t.index] as Map<String, dynamic>;
    // 同區塊裡解析結果相同的景點，這是第幾個（編輯、刪除靠它定位）
    var occurrence = 0;
    for (var i = 0; i < t.index; i++) {
      if (mapEquals(items[i] as Map<String, dynamic>, data)) occurrence++;
    }
    return MaterialPageRoute<void>(
      builder: (_) => LocationItemDetailScreen(
        item: PlaceItemView(schema, data),
        sourcePath: note.filePath,
        section: t.section,
        occurrence: occurrence,
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}

class _HitTile extends StatelessWidget {
  final SearchHit hit;
  final VoidCallback onTap;
  const _HitTile({required this.hit, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = hit.entry;
    final titleHit = hit.line == null;
    final line = hit.line;
    return ListTile(
      title: Text.rich(
        highlightedSpan(
          entry.title,
          titleHit ? hit.ranges : const [],
          theme.colorScheme.primaryContainer,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (line != null)
            Text.rich(
              highlightedSpan(
                line,
                hit.ranges,
                theme.colorScheme.primaryContainer,
                maxLength: 80,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          if (entry.context != null)
            Text(
              entry.context!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// 把 [ranges] 標上底色；太長時只留第一個命中附近 [maxLength] 個字。
@visibleForTesting
TextSpan highlightedSpan(
  String text,
  List<({int start, int end})> ranges,
  Color color, {
  int? maxLength,
}) {
  var from = 0;
  var to = text.length;
  var prefix = '';
  var suffix = '';
  if (maxLength != null && text.length > maxLength) {
    final first = ranges.isEmpty ? 0 : ranges.first.start;
    from = (first - 15).clamp(0, text.length - maxLength);
    to = from + maxLength;
    if (from > 0) prefix = '…';
    if (to < text.length) suffix = '…';
  }
  final spans = <InlineSpan>[];
  var at = from;
  for (final r in ranges) {
    if (r.end <= from || r.start >= to) continue;
    final s = r.start < from ? from : r.start;
    final e = r.end > to ? to : r.end;
    if (s > at) spans.add(TextSpan(text: text.substring(at, s)));
    spans.add(
      TextSpan(
        text: text.substring(s, e),
        style: TextStyle(backgroundColor: color, fontWeight: FontWeight.bold),
      ),
    );
    at = e;
  }
  if (at < to) spans.add(TextSpan(text: text.substring(at, to)));
  return TextSpan(
    children: [
      TextSpan(text: prefix),
      ...spans,
      TextSpan(text: suffix),
    ],
  );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/widgets/itinerary/day_todo_box.dart';

/// 單日頁的時間軸縮放：每小時的高度
const List<({String label, double hourHeight})> dayZoomLevels = [
  (label: '小', hourHeight: 56),
  (label: '中', hourHeight: 80),
  (label: '大', hourHeight: 112),
];

/// 預設的縮放（中）
const int defaultDayZoom = 1;

/// 開某一天的單日頁
Future<void> openDayScreen(
  BuildContext context, {
  required ItineraryNote note,
  required String section,
  required int index,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DayScreen(note: note, section: section, index: index),
  ),
);

/// 單日頁：一整頁的時間軸，每小時比行程頁的縮小版高，項目看得清楚、也好拖曳。
/// 編輯（點項目、點空白新增、長按拖曳換時間、拖下緣調時長）都在這裡；
/// 可以左右滑動（或用標題列的箭頭）切到同一個區塊的前一天、後一天。
class DayScreen extends ConsumerStatefulWidget {
  /// 進入頁面時的筆記；之後以最新解析的內容為準
  final ItineraryNote note;

  /// 這一天所在的區塊（H2）標題與它在該區塊單日項目裡的序號
  final String section;
  final int index;

  const DayScreen({
    super.key,
    required this.note,
    required this.section,
    required this.index,
  });

  @override
  ConsumerState<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends ConsumerState<DayScreen> {
  late final PageController _pages = PageController(initialPage: widget.index);
  late int _page = widget.index;
  int _zoom = defaultDayZoom;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  String _plain(String title) => title.replaceFirst(RegExp(r'^#+\s*'), '');

  void _go(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final latest = ref.watch(noteByPathProvider(widget.note.filePath)).value;
    final note = latest is ItineraryNote ? latest : widget.note;
    final schema = ref.watch(activeSchemaProvider);
    final items = [
      for (final item in (note.data[widget.section] as List? ?? const []))
        item as Map<String, dynamic>,
    ];
    if (schema == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (items.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('這一天已經不存在。', key: Key('day-screen-gone')),
        ),
      );
    }
    final page = _page.clamp(0, items.length - 1);
    final title = _plain(DayItemView(schema.dayItem, items[page]).title);

    return Scaffold(
      appBar: AppBar(
        title: Text(title, key: const Key('day-screen-title')),
        actions: [
          IconButton(
            key: const Key('day-prev'),
            tooltip: '前一天',
            icon: const Icon(Icons.chevron_left),
            onPressed: page > 0 ? () => _go(page - 1) : null,
          ),
          IconButton(
            key: const Key('day-next'),
            tooltip: '後一天',
            icon: const Icon(Icons.chevron_right),
            onPressed: page < items.length - 1 ? () => _go(page + 1) : null,
          ),
          PopupMenuButton<int>(
            key: const Key('day-zoom'),
            tooltip: '時間軸大小',
            icon: const Icon(Icons.zoom_in),
            initialValue: _zoom,
            onSelected: (v) => setState(() => _zoom = v),
            itemBuilder: (_) => [
              for (final (i, level) in dayZoomLevels.indexed)
                PopupMenuItem(
                  key: Key('day-zoom-$i'),
                  value: i,
                  child: Text('時間軸：${level.label}'),
                ),
            ],
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: items.length,
        onPageChanged: (p) => setState(() => _page = p),
        itemBuilder: (context, i) => _DayPage(
          note: note,
          section: widget.section,
          items: items,
          index: i,
          schema: schema,
          hourHeight: dayZoomLevels[_zoom].hourHeight,
        ),
      ),
    );
  }
}

class _DayPage extends ConsumerWidget {
  final ItineraryNote note;
  final String section;
  final List<Map<String, dynamic>> items;
  final int index;
  final dynamic schema;
  final double hourHeight;

  const _DayPage({
    required this.note,
    required this.section,
    required this.items,
    required this.index,
    required this.schema,
    required this.hourHeight,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = DayItemView(schema.dayItem, items[index]);
    final content = day.content ?? '';
    final actions = DayItemActions(
      ref: ref,
      note: note,
      section: section,
      items: items,
      index: index,
      schema: schema,
    );
    final body = DayBody.parse(content);
    return Stack(
      children: [
        ListView(
          key: Key('day-page-$index'),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
          children: [
            if (day.date != null)
              DayTodoBox(
                todos: todosCovering(collectTodos([note], schema), day.date!),
              ),
            if (content.isNotEmpty)
              actions.buildContent(context, content, hourHeight: hourHeight)
            else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('這一天還沒有項目。', key: Key('day-empty')),
              ),
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            key: const Key('day-add'),
            icon: const Icon(Icons.add),
            label: const Text('新增項目'),
            onPressed: () => actions.addItem(
              context,
              body.suggestedStart(body.blocks.length).minutes,
            ),
          ),
        ),
      ],
    );
  }
}

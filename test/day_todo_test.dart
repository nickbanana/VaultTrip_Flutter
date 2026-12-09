import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
    '## ✅ 待辦事項\n\n'
    '- [ ] 訂晚餐 📅 2025-10-18\n'
    '- [ ] 買票 🛫 2025-10-15 📅 2025-10-20\n'
    '- [x] 辦網卡 📅 2025-10-18\n'
    '- [ ] 晚一點的事 📅 2025-10-25\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  final schema = SchemaLoader().parse(builtIn);
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_day_todo');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  ItineraryNote parse() =>
      SchemaParser(
            schema,
          ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
          as ItineraryNote;

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
        ],
        child: MaterialApp(builder: legacyMaterialBridge, home: home),
      ),
    );
    await settle(tester);
  }

  test('todosCovering／openTodoDaysInMonth', () {
    final note = parse();
    final todos = collectTodos([note], schema);
    expect(todos, hasLength(4));
    expect(
      todosCovering(todos, DateTime(2025, 10, 18)).map((t) => t.todo.text),
      ['訂晚餐', '買票', '辦網卡'],
    );
    // 已完成的不算有待辦的日子；25 號只有「晚一點的事」
    final days = openTodoDaysInMonth(todos, 2025, 10);
    expect(days, {
      ...List.generate(6, (i) => 15 + i), // 買票 15–20
      18,
      25,
    });
    expect(openTodoDaysInMonth(todos, 2025, 11), isEmpty);
  });

  group('行程頁：每一天上方列出涵蓋那天的待辦', () {
    testWidgets('單日與跨多日的都出現，沒涵蓋的不出現；可勾選', (tester) async {
      await pump(tester, ItineraryDetailScreen(note: parse()));
      final box = find.byKey(const Key('day-todo-box'));
      expect(box, findsOneWidget);
      Finder inBox(String text) =>
          find.descendant(of: box, matching: find.textContaining(text));
      expect(inBox('訂晚餐'), findsOneWidget);
      expect(inBox('買票'), findsOneWidget);
      expect(inBox('辦網卡'), findsOneWidget); // 已完成的也列出（劃線）
      expect(inBox('晚一點的事'), findsNothing);

      // 排序：買票（15 日開始）、訂晚餐（18 日）、已完成的辦網卡
      await tester.tap(find.byKey(const Key('day-todo-check-1')));
      await tester.pumpAndSettle();
      await settle(tester);
      expect(
        trip.readAsStringSync(),
        _trip.replaceFirst('- [ ] 訂晚餐', '- [x] 訂晚餐'),
      );
    });
  });

  group('月曆：日期格的待辦標示與選取日的待辦', () {
    Future<void> openCalendar(WidgetTester tester) async {
      final note = parse();
      await pump(
        tester,
        Scaffold(
          body: ItineraryCalendar(
            days: collectCalendarDays([note], schema),
            todos: collectTodos([note], schema),
          ),
        ),
      );
    }

    testWidgets('有未完成待辦涵蓋的日子有標示', (tester) async {
      await openCalendar(tester);
      for (final d in [15, 18, 20, 25]) {
        expect(find.byKey(Key('todo-dot-$d')), findsOneWidget, reason: '$d');
      }
      expect(find.byKey(const Key('todo-dot-14')), findsNothing);
      expect(find.byKey(const Key('todo-dot-21')), findsNothing);
    });

    testWidgets('選到行程日：待辦在行程上方，標示來源，可勾選', (tester) async {
      await openCalendar(tester);
      await tester.tap(find.text('18').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-todo-box')), findsOneWidget);
      expect(find.text('行程'), findsWidgets); // 來源（筆記標題）
      await tester.tap(find.byKey(const Key('day-todo-check-0')));
      await tester.pumpAndSettle();
      await settle(tester);
      expect(
        trip.readAsStringSync(),
        _trip.replaceFirst('- [ ] 買票', '- [x] 買票'),
      );
    });

    testWidgets('這天沒有行程、但有待辦涵蓋：仍列出待辦', (tester) async {
      await openCalendar(tester);
      await tester.tap(find.text('16'));
      await tester.pumpAndSettle();
      expect(find.text('這天沒有行程'), findsNothing);
      expect(find.byKey(const Key('day-todo-box')), findsOneWidget);
      expect(find.textContaining('買票'), findsOneWidget);
    });

    testWidgets('沒有行程也沒有待辦的日子：這天沒有行程', (tester) async {
      await openCalendar(tester);
      await tester.tap(find.text('28'));
      await tester.pumpAndSettle();
      expect(find.text('這天沒有行程'), findsOneWidget);
    });
  });
}

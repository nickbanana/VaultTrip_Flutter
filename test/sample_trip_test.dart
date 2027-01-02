import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/pick_one.dart';
import 'package:vault_trip/services/itinerary/postpone.dart';
import 'package:vault_trip/services/ai/ai_agent.dart';
import 'package:vault_trip/services/ai/ai_apply.dart';
import 'package:vault_trip/services/ai/ai_diff.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_guide.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/services/ai/ai_reply.dart';
import 'package:vault_trip/services/export/day_text_export.dart';
import 'package:vault_trip/services/export/export_options.dart';
import 'package:vault_trip/services/itinerary/day_list.dart';
import 'package:vault_trip/services/itinerary/day_hotels.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/day_progress.dart';
import 'package:vault_trip/services/itinerary/day_route.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/itinerary/nearby_places.dart';
import 'package:vault_trip/services/maps_url.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/note_transports.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/place_rename.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/itinerary/show_cards.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/itinerary/shopping_settlement.dart';
import 'package:vault_trip/services/itinerary/shopping_summary.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/reminders/reminder_plan.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/closed_days.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_migration.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/stay_list.dart'
    show confirmationKeys;
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/services/search/search_index.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

// 範例旅途資料夾 docs/sample-trip 的守門測試。
// 這份範例要展示 app 的所有功能（對照見 docs/sample-trip.md）；新增功能或調整
// schema.yml 之後，要同步修改範例，並讓這裡的檢查反映新功能。
const _dir = 'docs/sample-trip';
const _builtIn = 'assets/schemas/trip_schema_v1.yml';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final schema = SchemaLoader().parse(_read(_builtIn));
  final parser = SchemaParser(schema);
  ParsedNote parse(String name) =>
      parser.parse(filePath: name, content: _read('$_dir/$name'));

  final itinerary = parse('行程-東京春遊.md') as ItineraryNote;
  final places = parse('景點-東京.md') as LocationNote;

  test('待選行程：範例資料夾裡兩個檔案，一個有景點連結、一個用「區域：」分區', () {
    final trips = collectWishlist(
      notes: [itinerary, places, parse('待選行程/谷根千散步.md'), parse('待選行程/川越一日.md')],
      schema: schema,
      index: VaultLinkIndex(
        filePaths: ['行程-東京春遊.md', '景點-東京.md', '待選行程/谷根千散步.md', '待選行程/川越一日.md'],
      ),
      folder: '待選行程',
    );
    expect(trips.map((t) => (t.title, t.region)), [
      ('川越一日', '川越'),
      ('谷根千散步', '景點-東京'),
    ]);
    expect(trips.every((t) => !t.scheduled), isTrue);
  });

  test('範例的 schema.yml 和內建 schema 一字不差', () {
    expect(_read('$_dir/schema.yml'), _read(_builtIn));
  });

  test('候選行程是一般筆記', () {
    expect(parse('候選行程-東京.md'), isA<GenericNote>());
  });

  group('行程：單日與時間', () {
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    String content(int i) => days[i][SchemaParser.itemContentKey] as String;
    final bodies = [
      for (var i = 0; i < days.length; i++) DayBody.parse(content(i)),
    ];
    final blocks = [for (final b in bodies) ...b.blocks.where((x) => x.isItem)];

    test('四天，日期連續', () {
      expect(days.map((d) => '${d['年']}/${d['月']}/${d['日']}').toList(), [
        '2027/03/12',
        '2027/03/13',
        '2027/03/14',
        '2027/03/15',
      ]);
    });

    test('每一天 parse → toText 逐字相同、時間排序正確', () {
      for (var i = 0; i < bodies.length; i++) {
        expect(bodies[i].toText(), content(i));
        expect(bodies[i].isSortedByTime(), isTrue, reason: '第 ${i + 1} 天');
      }
    });

    test('展示到各種項目：時間範圍、只有開始、全日、巢狀、跨午夜、不同寫法', () {
      expect(blocks.any((b) => b.time?.end != null), isTrue, reason: '時間範圍');
      expect(
        blocks.any((b) => b.time != null && b.time!.end == null),
        isTrue,
        reason: '只有開始時間',
      );
      expect(blocks.any((b) => b.time == null), isTrue, reason: '全日（沒有時間）');
      expect(blocks.any((b) => b.indent.isNotEmpty), isTrue, reason: '子項目');
      expect(
        blocks.any((b) => b.time?.crossesMidnight == true),
        isTrue,
        reason: '跨午夜',
      );
      expect(
        blocks.any((b) => b.text.startsWith('9:30–')),
        isTrue,
        reason: '沒補零、全形連字號的寫法（讓「整理時間寫法」有東西可整理）',
      );
    });

    test('備案：3/14 的成田特快有兩個備案，不上時間軸', () {
      final body = bodies[2];
      final main = [
        for (var i = 0; i < body.blocks.length; i++)
          if (body.alternativesOf(i).isNotEmpty) i,
      ].single;
      final alternatives = body.alternativesOf(main);
      expect(body.blocks[main].body, '搭成田特快到機場');
      expect(alternatives.map((a) => a.title), ['京成電鐵特急', 'Skyliner']);
      expect(alternatives.every((a) => a.time != null), isTrue);
      expect(
        timelineEventsOf(body).map((e) => e.index),
        isNot(contains(alternatives.first.index)),
      );
    });

    test('整天方案：3/13 有 Plan A／Plan B 與子方案，共用項目照常', () {
      final plans = bodies[1].plansOf()!;
      expect(plans.plans.map((p) => p.id), ['A', 'B']);
      expect(plans.plans.map((p) => p.condition), ['天氣好', '下雨']);
      expect(plans.plans[1].subPlans.map((p) => p.id), ['B1', 'B2']);
      expect(plans.plans.every((p) => !p.adopted), isTrue);
      // 採用只改一行，取消後與原文逐字相同
      final adopted = bodies[1].adoptPlan(plans.plans[0].index);
      expect(adopted.toText(), contains('- [x] Plan A（天氣好）：'));
      expect(adopted.clearAdoption(plans.plans[0].index).toText(), content(1));
      // 其他天沒有方案
      expect(bodies.where((b) => b.plansOf() != null), hasLength(1));
    });

    test('單項目編輯頁會用到的寫法：標題加景點、兩層說明', () {
      final day1 = bodies[0];
      // 3/12 的晚餐：標題 + 結尾的景點連結，景點在景點清單裡
      final dinner = day1.blocks.indexWhere((b) => b.text.contains('晚餐'));
      final dinnerDraft = draftFromItem(day1, dinner);
      expect(dinnerDraft.title, '晚餐');
      expect(dinnerDraft.place, '景點-東京#阿美橫町');
      expect(dinnerDraft.details, '河童橋道具街附近的拉麵\n花費：1,380 拉麵 #餐飲');
      // 淺草寺底下的說明有第二層
      final temple = day1.blocks.indexWhere(
        (b) => b.wholeWikilink?.endsWith('淺草寺') ?? false,
      );
      final templeDraft = draftFromItem(day1, temple);
      expect(templeDraft.title, '');
      expect(templeDraft.details.split('\n'), [
        '雷門拍照',
        '仲見世通買人形燒',
        '  人形燒要排隊（第二層說明）',
        '花費：500 御守 #購物',
        '花費：300 抽籤',
        '花費：400 人形燒 #餐飲',
      ]);
      // 沒有修改就存回去：原文逐字不變
      expect(
        applyItemDraft(
          day1,
          temple,
          templeDraft,
          original: templeDraft,
        ).toText(),
        content(0),
      );
    });

    test('只有 3/13 有時間重疊（展示重疊提示）', () {
      expect([for (final b in bodies) b.findOverlaps().length], [0, 1, 0, 0]);
    });

    test('景點引用都對得到景點清單裡的景點', () {
      final names = [
        for (final section in places.data.values.whereType<List>())
          for (final item in section.cast<Map<String, dynamic>>()) item['景點名稱'],
      ];
      final links = [for (final b in blocks) ?b.wholeWikilink];
      expect(links, isNotEmpty);
      for (final link in links) {
        expect(link, startsWith('景點-東京#'));
        expect(names, contains(link.split('#').last), reason: link);
      }
    });
  });

  group('待辦事項', () {
    final todos = todosOfSection(
      itinerary.data[schema.itinerary.todoHeading] as String,
    );
    final today = DateTime(2026, 12, 10);

    test('完成與未完成、有無日期、各種日期組合', () {
      expect(todos.any((t) => t.done), isTrue);
      expect(todos.any((t) => !t.done), isTrue);
      expect(todos.any((t) => t.start == null && t.due == null), isTrue);
      expect(todos.any((t) => t.start == null && t.due != null), isTrue);
      expect(todos.any((t) => t.start != null && t.due != null), isTrue);
      expect(todos.any((t) => t.start != null && t.due == null), isTrue);
      expect(todos.any((t) => t.children > 0), isTrue, reason: '有子項目');
    });

    test('提醒：有時間與只寫日期（預設 09:00）；都在 2026-12-10 之後', () {
      final reminders = [
        for (final t in todos)
          if (t.reminder != null) t.reminder!,
      ];
      expect(reminders.any((r) => r.hour != defaultReminderHour), isTrue);
      expect(
        reminders.any((r) => r.hour == defaultReminderHour && r.minute == 0),
        isTrue,
      );
      expect(
        reminders,
        everyElement(predicate<DateTime>((r) => r.isAfter(today))),
      );
    });

    test('出門提醒：標 #出門、有提醒，提醒在當天的項目之前', () {
      final todo = todos.singleWhere((t) => t.text.contains('#出門'));
      expect(todo.text, startsWith('出門：'));
      expect(todo.due, DateTime(2027, 3, 12));
      expect(todo.reminder, DateTime(2027, 3, 12, 14, 30));
    });

    test('提醒標明日本時間', () {
      expect(
        todos.where((t) => t.reminderZone == 'Asia/Tokyo').map((t) => t.text),
        contains(startsWith('預約 teamLab')),
      );
    });

    test('分組：進行中、逾期、還沒到、沒有日期都有', () {
      final open = todos.where((t) => !t.done);
      final buckets = {for (final t in open) t.bucketOf(today)};
      expect(
        buckets,
        containsAll(TodoBucket.values.where((b) => b != TodoBucket.done)),
      );
      expect(open.any((t) => t.isOverdue(today)), isTrue, reason: '有逾期的');
    });

    test('3/13 當天有待辦涵蓋（單日待辦顯示在那一天）', () {
      final all = [for (final t in todos) NoteTodo(itinerary, t)];
      expect(todosCovering(all, DateTime(2027, 3, 13)), isNotEmpty);
    });
  });

  test('公休日提醒：築地場外市場寫了週日公休（展示單日頁的公休警告）', () {
    final tsukiji = listedPlacesOf(
      places,
      schema,
    ).firstWhere((p) => p.name == '築地場外市場');
    expect(tsukiji.view.closedDays, '週日');
    expect(closedPlacesOn(DateTime(2027, 3, 14), [tsukiji]), [tsukiji]);
    expect(closedPlacesOn(DateTime(2027, 3, 16), [tsukiji]), isEmpty);
  });

  group('地圖：缺座標與當天地圖', () {
    test('只有築地場外市場缺座標（展示「補座標」）', () {
      final missing = placesMissingCoordinates([places, itinerary], schema);
      expect(missing.map((p) => p.name), ['築地場外市場']);
      expect(missing.single.section, '🍜 美食推薦');
      expect(missing.single.noteTitle, places.title);
      expect(canWriteCoordinates(schema), isTrue);
    });

    test('3/14 引用一個沒座標、一個有座標的景點；3/15 沒有引用景點', () {
      final index = VaultLinkIndex(filePaths: ['景點-東京.md', '行程-東京春遊.md']);
      final days = (itinerary.data['📋 行程概要'] as List)
          .cast<Map<String, dynamic>>();
      List<ListedPlace> onDay(int i) => placesOnDay(
        body: DayBody.parse(days[i][SchemaParser.itemContentKey] as String),
        notes: [places, itinerary],
        schema: schema,
        index: index,
      );
      expect(onDay(2).map((p) => p.name), ['築地場外市場', '東京車站']);
      expect(onDay(2).map((p) => p.point == null), [true, false]);
      expect(onDay(3), isEmpty);
    });
  });

  test('當天地圖：3/12 有多個有座標的景點可連成虛線、切出整天路線與各段', () {
    final index = VaultLinkIndex(filePaths: ['景點-東京.md', '行程-東京春遊.md']);
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    final onDay = placesOnDay(
      body: DayBody.parse(days[0][SchemaParser.itemContentKey] as String),
      notes: [places, itinerary],
      schema: schema,
      index: index,
    );
    final points = [
      for (final p in onDay)
        if (p.point != null) p.point!,
    ];
    expect(points.length, greaterThanOrEqualTo(2));
    expect(routeSegments(points.length), isNotEmpty);
    expect(googleMapsRouteUri(points), isNotNull);
  });

  test('地圖檢視：3/12 依時間是示範飯店、淺草寺、阿美橫町；3/14 有一個缺座標', () {
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    DayRoute route(int day) => buildDayRoute(
      body: DayBody.parse(days[day][SchemaParser.itemContentKey] as String),
      lookup: buildPlaceLookup(
        notes: [places, itinerary],
        schema: schema,
        index: VaultLinkIndex(filePaths: ['景點-東京.md', '行程-東京春遊.md']),
      ),
    );
    expect(
      [for (final s in route(0).stops) '${s.number} ${s.place.name}'],
      ['1 示範飯店', '2 淺草寺', '3 阿美橫町'],
    );
    expect([for (final p in route(2).missing) p.name], ['築地場外市場']);
  });

  test('地圖檢視的飯店：3/13 用名稱對到、3/15 換飯店、3/16 用連結對到', () {
    final paths = ['景點-東京.md', '行程-東京春遊.md', '行程-0316加碼一天.md'];
    final notes = [for (final p in paths) parse(p)];
    final stays = collectStays(notes.whereType<ItineraryNote>(), schema);
    (List<String>, List<String>) hotels(int day) {
      final found = hotelsOfDay(
        date: DateTime(2027, 3, day),
        stays: stays,
        listed: listedPlacesOf(places, schema),
        lookup: buildPlaceLookup(
          notes: notes,
          schema: schema,
          index: VaultLinkIndex(filePaths: paths),
        ),
      );
      final all = [...found.starts, ...found.ends];
      expect(all.map((p) => p.point), everyElement(isNotNull));
      return (
        [for (final p in found.starts) p.name],
        [for (final p in found.ends) p.name],
      );
    }

    expect(hotels(12).$1, isEmpty);
    expect(hotels(12).$2, ['示範飯店']);
    expect(hotels(13).$1, ['示範飯店']);
    expect(hotels(13).$2, ['示範飯店']);
    expect(hotels(15).$1, ['示範飯店']);
    expect(hotels(15).$2, ['示範青年旅館']);
    expect(hotels(16).$1, ['示範青年旅館']);
    expect(hotels(16).$2, ['示範青年旅館']);
    expect(
      [for (final s in stays) s.stay.linkedName != null],
      [false, true, false],
    );
    // 卡片會提示選景點的只有這一間
    final lookup = buildPlaceLookup(
      notes: notes,
      schema: schema,
      index: VaultLinkIndex(filePaths: paths),
    );
    expect(
      [
        for (final s in stays)
          if (placeOfStay(s, listedPlacesOf(places, schema), lookup) == null)
            s.stay.name,
      ],
      ['示範膠囊旅館（備選，還沒決定）'],
    );
  });

  test('時間推算：3/16 16:20 正搭東武線，從晴空塔往淺草寺走了一半', () {
    const path = '行程-0316加碼一天.md';
    final note = parse(path) as ItineraryNote;
    final day = (note.data['📋 行程概要'] as List).first as Map<String, dynamic>;
    final body = DayBody.parse(day[SchemaParser.itemContentKey] as String);
    final progress = dayProgress(
      route: buildDayRoute(
        body: body,
        lookup: buildPlaceLookup(
          notes: [places, note],
          schema: schema,
          index: VaultLinkIndex(filePaths: ['景點-東京.md', path]),
        ),
      ),
      body: body,
      nowMinutes: 16 * 60 + 20,
    );
    expect(progress.phase, DayPhase.riding);
    expect(progress.dot!.from.place.name, '東京晴空塔');
    expect(progress.dot!.to.place.name, '淺草寺');
    expect(progress.dot!.fraction, 0.5);
    expect(progress.flowing, isTrue);
  });

  test('這附近還有：3/12 阿美橫町旁有還沒排進任何一天的上野公園（細節見 day_nearby_test）', () {
    final index = VaultLinkIndex(filePaths: ['景點-東京.md', '行程-東京春遊.md']);
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    final notes = [itinerary, places];
    final found = nearbyPlaces(
      dayPlaces: placesOnDay(
        body: DayBody.parse(days[0][SchemaParser.itemContentKey] as String),
        notes: notes,
        schema: schema,
        index: index,
      ),
      notes: notes,
      schema: schema,
      index: index,
    );
    expect(found.map((n) => n.place.name), ['上野公園']);
  });

  group('景點清單', () {
    final items = [
      for (final section in places.data.values.whereType<List>())
        ...section.cast<Map<String, dynamic>>(),
    ];

    test('每種欄位都有展示：網址、地址、經緯度、預算（有與沒有）、已預約（有與沒有）、備註', () {
      for (final key in ['網址', '地址', '緯度', '經度', '備註']) {
        expect(
          items.any((i) => '${i[key] ?? ''}'.isNotEmpty),
          isTrue,
          reason: key,
        );
      }
      expect(items.any((i) => '${i['預算'] ?? ''}'.isNotEmpty), isTrue);
      expect(items.any((i) => '${i['預算'] ?? ''}'.isEmpty), isTrue);
      expect(items.any((i) => '${i['已預約'] ?? ''}'.isNotEmpty), isTrue);
      expect(items.any((i) => '${i['已預約'] ?? ''}'.isEmpty), isTrue);
    });

    test('導航：座標、地圖 ID、只靠名稱搜尋三種都有展示', () {
      final view = [for (final i in items) PlaceItemView(schema.placeItem, i)];
      Map<String, String> query(String name) =>
          view.firstWhere((v) => v.name == name).directionsUri!.queryParameters;
      expect(query('示範飯店')['destination'], '35.712,139.793');
      expect(query('淺草寺')['destination_place_id'], isNotEmpty);
      expect(query('築地場外市場')['destination'], startsWith('築地場外市場 '));
      expect(view.every((v) => v.directionsUri != null), isTrue);
    });

    test('涵蓋多個區塊，沒有景點的區塊也留著', () {
      final withItems = places.data.entries
          .where((e) => e.value is List && (e.value as List).isNotEmpty)
          .length;
      expect(withItems, greaterThanOrEqualTo(4));
      expect(
        places.data.values.whereType<List>().any((l) => l.isEmpty),
        isTrue,
      );
    });
  });

  test('景點改名：範例裡指到淺草寺的連結全部一起換', () {
    final contents = {
      for (final f in Directory(_dir).listSync(recursive: true))
        if (f is File && f.path.endsWith('.md'))
          p.relative(f.path, from: _dir).replaceAll(r'\', '/'): f
              .readAsStringSync(),
    };
    final index = VaultLinkIndex(filePaths: contents.keys);
    final counts = <String, int>{};
    for (final MapEntry(key: path, value: content) in contents.entries) {
      final result = rewritePlaceLinks(
        content,
        sourcePath: path,
        index: index,
        listPath: '景點-東京.md',
        oldName: '淺草寺',
        newName: '雷門',
      );
      if (result.count > 0) counts[path] = result.count;
      expect(result.content, isNot(contains('#淺草寺')), reason: path);
    }
    expect(counts.keys, containsAll(['行程-東京春遊.md', '行程-0316加碼一天.md']));
    // 行程與「出門：」待辦
    expect(counts['行程-東京春遊.md'], greaterThanOrEqualTo(2));
  });

  group('schema 改名之後的遷移', () {
    const renames = [
      SectionRenamed(
        note: SchemaNoteKind.placeList,
        from: '🍜 美食推薦',
        to: '🍣 美食',
      ),
      FieldRenamed(type: FieldType.text, from: '地址', to: '住址'),
      FieldRenamed(type: FieldType.checkbox, from: '已預約', to: '訂好了'),
    ];

    test('景點清單：區塊標題與欄位標籤都改到，且只改標籤那幾個字', () {
      final original = _read('$_dir/景點-東京.md');
      final r = migrateNoteText(original, oldSchema: schema, renames: renames);
      expect(r.count.sections, 1);
      expect(r.count.fields, greaterThan(0));
      expect(r.text, contains('## 🍣 美食'));
      expect(r.text, isNot(contains('## 🍜 美食推薦')));
      expect(r.text, isNot(contains('- 地址：')));
      expect(r.text, contains('- [x] 訂好了'));
      // 把改的字換回來就是原文
      expect(
        r.text
            .replaceAll('## 🍣 美食', '## 🍜 美食推薦')
            .replaceAll('- 住址：', '- 地址：')
            .replaceAll('] 訂好了', '] 已預約'),
        original,
      );
    });

    test('行程與候選行程沒有景點清單的區塊，不會被動到', () {
      for (final name in ['行程-東京春遊.md', '候選行程-東京.md']) {
        final text = _read('$_dir/$name');
        expect(
          migrateNoteText(text, oldSchema: schema, renames: renames).text,
          text,
          reason: name,
        );
      }
    });
  });

  group('代購清單', () {
    final heading = schema.itinerary.shoppingHeading!;
    final sharedNote = parse('代購清單.md');
    // 獨立的代購清單筆記（整個旅途共用）加行程筆記裡舊寫法的代購區塊
    final all = collectShopping([itinerary, sharedNote], schema);
    final items = [for (final s in all) s.item];

    test('代購清單.md 是一般筆記，靠內容辨識成獨立的代購清單筆記', () {
      expect(sharedNote, isA<GenericNote>());
      expect(shoppingNotes([itinerary, sharedNote], schema), [sharedNote]);
      expect(all.where((s) => s.standalone), hasLength(6));
      expect(all.where((s) => !s.standalone).first.item.name, '自己想吃的零食');
    });

    test('行程筆記裡的代購項目有得搬（搬移工具的示範）', () {
      final movable = findMovableShopping(all);
      expect(movable.map((m) => m.item.name), contains('自己想吃的零食'));
      expect(movable.every((m) => m.path == itinerary.filePath), isTrue);
      final plan = planShoppingMigration(
        schema: schema,
        moves: movable,
        sourceContents: {
          itinerary.filePath: _read('$_dir/${itinerary.filePath}'),
        },
        targetContent: _read('$_dir/${sharedNote.filePath}'),
      );
      expect(plan.sources[itinerary.filePath], isNot(contains('自己想吃的零食')));
      expect(plan.target, contains('自己想吃的零食'));
    });

    test('退熱貼有參考圖片，檔案存在', () {
      final path = items.firstWhere((i) => i.name == '退熱貼').images.single;
      expect(path, '附件/代購/退熱貼-20270102-153012.jpg');
      final bytes = File('$_dir/$path').readAsBytesSync();
      expect(bytes.length, lessThan(100 * 1024));
      expect(img.decodeJpg(bytes), isNotNull);
      // 手機相簿不列出這個資料夾的圖
      expect(File('$_dir/附件/代購/.nomedia').existsSync(), isTrue);
    });

    test('結算：小明已買未收款的抹茶巧克力換算成台幣', () {
      final expenses = schema.dayItem.expenses;
      expect(
        settlementText(
          ShoppingSettlement(
            client: '小明',
            items: [
              for (final i in items)
                if (i.client == '小明' && i.done && !i.received) i,
            ],
            rate: expenses.rate,
            unit: expenses.unit,
            rateUnit: expenses.rateUnit,
          ),
        ),
        '小明的代購\n・抹茶巧克力　980 円\n合計 980 円\n'
        '匯率 0.21 → 206 台幣\n應付 206 台幣',
      );
    });

    test('內建 schema 有 shopping 旗標', () {
      expect(
        schema.itinerary.sections.where((s) => s.shopping).single.heading,
        heading,
      );
    });

    test('結構化項目與舊寫法都解析得到', () {
      final structured = items.where((i) => i.hasCheckbox).toList();
      expect(structured.map((i) => i.name), [
        '退熱貼',
        '東京香蕉',
        '抹茶巧克力',
        '護手霜',
        '東京限定扭蛋',
        '自動鉛筆',
        '自己想吃的零食',
      ]);
      expect(items.where((i) => !i.hasCheckbox), hasLength(2));
      final first = structured.first;
      expect(first.client, '小明');
      expect(first.quantity, 2);
      expect(first.budget, 1000);
      expect(first.placeName, '阿美橫町');
      expect(first.urls, ['https://example.com/item/123']);
      expect(structured[1].received, isTrue);
      // 東京香蕉：單項預算 × 3；實付總額（折扣後）優先於單價 × 數量
      expect(structured[1].budgetTotal, 4500);
      expect(structured[1].paidSum, 4100);
      expect(structured[1].paidTotal, 4100);
      // 自動鉛筆保留舊寫法 `預算：`，仍讀成單價
      expect(structured.firstWhere((i) => i.name == '自動鉛筆').budget, 600);
    });

    test('摘要與分組', () {
      final summary = ShoppingSummary.of(items.where((i) => i.hasCheckbox));
      expect(summary.bought, 2);
      expect(summary.total, 7);
      expect(summary.budget, 10200);
      expect(summary.receivable, 5080);
      expect(summary.collected, 4100);
      final groups = groupShopping(items, ShoppingGrouping.client);
      expect(groups.map((g) => g.title), [
        '小明',
        '媽媽',
        '阿姨',
        '小華',
        ownClientLabel,
        legacyGroupLabel,
      ]);
      final unreceived = groupShopping(
        items,
        ShoppingGrouping.client,
        filter: ShoppingFilter.unreceived,
      );
      expect(unreceived.single.items.single.name, '抹茶巧克力');
    });

    test('多個候選景點：地點有兩個連結，依地點分組歸在「多個候選」', () {
      final pencil = items.firstWhere((i) => i.name == '自動鉛筆');
      expect(pencil.placeLinks, ['景點-東京#上野公園|上野公園', '景點-東京#東京晴空塔|東京晴空塔']);
      final groups = groupShopping(items, ShoppingGrouping.place);
      expect(
        groups.firstWhere((g) => g.title == multiPlaceLabel).items.single.name,
        '自動鉛筆',
      );
      final index = VaultLinkIndex(
        filePaths: ['景點-東京.md', '行程-東京春遊.md', '代購清單.md'],
      );
      for (final place in ['上野公園', '東京晴空塔']) {
        expect(
          shoppingAtPlace(
            all,
            filePath: '景點-東京.md',
            placeName: place,
            index: index,
          ).map((s) => s.item.name),
          ['自動鉛筆'],
        );
      }
    });

    test('預計購買日：沒填的就是未定哪天', () {
      expect(items.where((i) => i.date != null).map((i) => i.name), [
        '退熱貼',
        '護手霜',
      ]);
      final groups = groupShopping(items, ShoppingGrouping.date);
      expect(groups.map((g) => g.title), [
        '2027/03/13',
        '2027/03/14',
        noDateLabel,
        legacyGroupLabel,
      ]);
    });

    test('匯出：預設不帶代購（原文也不輸出）；開啟後單日只列那天、整份列全部', () {
      final day = daySections(itinerary, schema, DateTime(2027, 3, 13));
      final shopping = items.where((i) => i.date == DateTime(2027, 3, 13));
      final view = DayItemView(
        schema.dayItem,
        (itinerary.data['📋 行程概要'] as List)
            .cast<Map<String, dynamic>>()
            .firstWhere((d) => d['日'].toString() == '13'),
      );
      String export(DayExportOptions o) => exportDayText(
        day: view,
        body: DayBody.parse(view.content ?? ''),
        options: o,
        expenseSchema: schema.dayItem.expenses,
        sections: day,
        shopping: shopping.toList(),
      );
      final off = export(DayExportOptions.family);
      expect(off, isNot(contains('退熱貼')));
      expect(off, isNot(contains('委託')));
      // 航班區塊沒有任何一行寫到 3/13：整段不輸出，不退回區塊全文
      expect(off, isNot(contains('CI100')));
      expect(off, isNot(contains('CI101')));
      final on = export(
        DayExportOptions.family.copyWith(includeShopping: true),
      );
      expect(on, contains('代購清單\n小明\n・退熱貼 ×2（阿美橫町，藍色包裝）'));
      expect(on, isNot(contains(' 円')));
      expect(on, contains('https://example.com/item/123'));
      final priced = export(
        DayExportOptions.family.copyWith(
          includeShopping: true,
          includeShoppingPrices: true,
        ),
      );
      expect(priced, contains('單項預算 1,000 円（共 2,000 円）'));
    });

    test('地點連到景點：景點詳情的「要買的代購」', () {
      final index = VaultLinkIndex(
        filePaths: ['景點-東京.md', '行程-東京春遊.md', '代購清單.md'],
      );
      final at = shoppingAtPlace(
        all,
        filePath: '景點-東京.md',
        placeName: '阿美橫町',
        index: index,
      );
      expect(at.map((s) => s.item.name), ['退熱貼']);
      expect(
        shoppingAtPlace(
          all,
          filePath: '景點-東京.md',
          placeName: '淺草寺',
          index: index,
        ),
        isEmpty,
      );
    });

    test('這天會經過的景點有要買的：範例的阿美橫町有退熱貼', () {
      final index = VaultLinkIndex(
        filePaths: ['景點-東京.md', '行程-東京春遊.md', '代購清單.md'],
      );
      final found = shoppingOnRoute(
        all,
        places: [(filePath: '景點-東京.md', name: '阿美橫町')],
        index: index,
      );
      // 東京限定扭蛋的地點是整份清單：經過東京的任何景點都提醒
      expect(
        [for (final f in found) '${f.shopping.item.name}・${f.placeName}'],
        ['退熱貼・阿美橫町', '東京限定扭蛋・景點-東京'],
      );
      expect(
        shoppingOnRoute(
          all,
          places: [(filePath: '景點-東京.md', name: '淺草寺')],
          index: index,
        ).map((f) => f.shopping.item.name),
        ['東京限定扭蛋'],
      );
    });

    test('委託人名單檔', () {
      final roster = parseClientRoster(_read('$_dir/委託人.md'));
      expect(roster, ['小明', '媽媽', '阿姨', '小華']);
      expect(clientChoices(roster, items), roster);
    });
  });

  group('住宿與當天的其他區塊', () {
    final stays = collectStays([itinerary], schema);

    test('住宿區塊：入住退房、地址、訂房代碼、取消期限都解析得到', () {
      expect(stays, hasLength(1));
      final s = stays.single.stay;
      expect(s.name, '示範飯店（含早餐，已預約）');
      expect(s.checkIn, DateTime(2027, 3, 12, 15));
      expect(s.checkOut, DateTime(2027, 3, 15, 11));
      expect(s.address, contains('東京都台東區'));
      expect(s.confirmation, 'DEMO-12345');
      expect(s.cancelBy, DateTime(2027, 3, 10, 23, 59));
      expect(s.cancelZone, 'Asia/Tokyo');
      expect(s.notes, hasLength(1));
    });

    test('今晚住宿：3/12–3/14 三晚有，3/15 退房那天沒有', () {
      for (final d in [12, 13, 14]) {
        expect(staysOnNight(stays, DateTime(2027, 3, d)), hasLength(1));
      }
      expect(staysOnNight(stays, DateTime(2027, 3, 15)), isEmpty);
    });

    test('取消期限提醒：期限前 24 小時（JST），過了就不排', () {
      final plan = planReminders(const [], DateTime(2027, 3, 1), stays: stays);
      expect(plan, hasLength(1));
      expect(plan.single.at, DateTime(2027, 3, 9, 23, 59));
      expect(plan.single.zone, 'Asia/Tokyo');
      expect(plan.single.title, contains('示範飯店'));
      expect(
        planReminders(const [], DateTime(2027, 3, 11), stays: stays),
        isEmpty,
      );
    });

    test('其他區塊：3/12 只列寫到 3/12 的交通；區間 3/12–3/15 涵蓋中間的 3/13', () {
      final day12 = daySections(itinerary, schema, DateTime(2027, 3, 12));
      final transport = day12.firstWhere((s) => s.heading.contains('交通'));
      expect(transport.matched, contains('成田機場 → 京成電鐵'));
      expect(transport.matched, contains('Suica'));
      expect(transport.matched, isNot(contains('3/14：')));
      final day13 = daySections(itinerary, schema, DateTime(2027, 3, 13));
      final t13 = day13.firstWhere((s) => s.heading.contains('交通'));
      expect(t13.matched, '- 3/12–3/15：Suica 通用，進出站直接刷（日期區間：中間的 3/13 也會顯示）');
      expect(
        day13.where((s) => s.matched != null && !s.heading.contains('交通')),
        isEmpty,
      );
      // 獨立代購清單筆記裡寫了 `日期：2027-03-13` 的項目，那天也會列在其他資訊
      final shared = shoppingNoteSections(
        [itinerary, parse('代購清單.md')],
        schema,
        DateTime(2027, 3, 13),
      );
      expect(shared.map((s) => s.isShopping), [true]);
      expect(shared.single.matched, contains('退熱貼'));
      expect(
        shoppingNoteSections([parse('代購清單.md')], schema, DateTime(2027, 3, 12)),
        isEmpty,
      );
    });
  });

  test('桌面小工具：3/13 只算共用項目，採用 Plan A 後加上台場', () {
    List<WidgetEntry> day13(ItineraryNote note) => [
      for (final e in collectWidgetEntries(collectCalendarDays([note], schema)))
        if (e.start.day == 13) e,
    ];
    final titles = day13(itinerary).map((e) => e.title);
    expect(titles, containsAll(['飯店早餐', '午餐', 'teamLab 預約入場']));
    expect(titles.any((t) => t.contains('百合海鷗號')), isFalse);

    final adopted =
        parser.parse(
              filePath: '行程-東京春遊.md',
              content: _read(
                '$_dir/行程-東京春遊.md',
              ).replaceFirst('- Plan A（天氣好）', '- [x] Plan A（天氣好）'),
            )
            as ItineraryNote;
    expect(day13(adopted).any((e) => e.title.contains('百合海鷗號')), isTrue);

    // 3/13 10:15：早餐還沒結束，先顯示它（進行中）
    final frames = planWidgetFrames(
      collectWidgetEntries(collectCalendarDays([itinerary], schema)),
      DateTime(2027, 3, 13, 10, 15),
      days: 1,
    );
    expect(frames.first.title, '飯店早餐');
    expect(frames.first.header, endsWith('進行中'));
  });

  test('旅途記帳：項目底下多筆花費、最上層的當天雜支、整趟合計；3/14 沒有花費', () {
    final days = tripExpenses([itinerary], schema);
    expect(days.map((d) => d.date?.day), [12, 13, 15]);
    final first = days.first.expenses;
    expect(first.groups.map((g) => g.title), ['淺草寺', '晚餐']);
    expect(first.groups.first.entries.map((e) => e.label), ['御守', '抽籤', '人形燒']);
    expect(first.total, 2580);
    expect(days[1].expenses.total, 800 + 1800 + 3800);
    expect(days[2].expenses.groups.single.title, isNull);
    expect(days[2].expenses.total, 3200);
    final expenses = schema.dayItem.expenses;
    expect(expenses.unit, '円');
    expect(expenses.rate, 0.21);
    expect(formatConverted(expenses, first.total), '約 542 台幣');
    // 分類：#標籤；沒標的歸「未分類」，順序照 schema 的 categories
    expect(expenses.categories, ['餐飲', '交通', '購物', '住宿', '門票', '其他']);
    expect(first.groups.first.entries.map((e) => e.category), [
      '購物',
      null,
      '餐飲',
    ]);
    final totals = categoryTotals(days.map((d) => d.expenses), expenses);
    expect(totals.map((t) => (t.name, t.amount)), [
      ('餐飲', 400 + 1380 + 1800),
      ('交通', 800),
      ('購物', 500 + 3200),
      ('門票', 3800),
      ('未分類', 300),
    ]);
  });

  test('全域搜尋：範例的行程、景點、待辦、一般筆記都搜得到', () {
    final index = buildSearchIndex((
      notes: [itinerary, places, parse('候選行程-東京.md')],
      schema: schema,
    ));
    Set<SearchKind> kindsOf(String query) => {
      for (final h in searchEntries(index, query)) h.entry.kind,
    };
    expect(kindsOf('阿美橫町'), {
      SearchKind.itinerary,
      SearchKind.place,
      SearchKind.note,
    });
    expect(kindsOf('辦護照'), {SearchKind.todo});
    expect(kindsOf('谷根千'), {SearchKind.note});
    // 全形英數視為半形
    expect(kindsOf('ＣＩ１００'), {SearchKind.itinerary});
  });

  test('單日匯出：範例每一天都能匯出成沒有 markdown 語法的純文字', () {
    final lookup = buildPlaceLookup(
      notes: [itinerary, places],
      schema: schema,
      index: VaultLinkIndex(filePaths: ['行程-東京春遊.md', '景點-東京.md']),
    );
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    String export(int i, DayExportOptions options) {
      final day = DayItemView(schema.dayItem, days[i]);
      return exportDayText(
        day: day,
        body: DayBody.parse(day.content ?? ''),
        options: options,
        expenseSchema: schema.dayItem.expenses,
        lookup: lookup,
        sections: daySections(itinerary, schema, day.date!),
      );
    }

    for (var i = 0; i < days.length; i++) {
      final text = export(i, DayExportOptions.family);
      expect(text, isNot(contains('[[')), reason: '第 $i 天');
      expect(text, isNot(contains('](')), reason: '第 $i 天');
    }
    // 3/12：景點引用換成名稱＋地址與地圖連結；花費預設不輸出，打開才有
    expect(export(0, DayExportOptions.family), contains('淺草寺（'));
    expect(export(0, DayExportOptions.family), isNot(contains('花費')));
    expect(
      export(0, DayExportOptions.family.copyWith(includeExpenses: true)),
      contains('花費：500 御守 #購物'),
    );
    // 3/13：兩個方案都還沒採用，全部列出
    expect(export(1, DayExportOptions.family), contains('Plan B（下雨）'));
    // 3/14：備案可以關掉
    expect(export(2, DayExportOptions.family), contains('備案'));
    expect(
      export(2, DayExportOptions.family.copyWith(includeAlternatives: false)),
      isNot(contains('備案')),
    );
  });

  group('有訂位的交通', () {
    final trip = [itinerary, parse('行程-0316加碼一天.md') as ItineraryNote];
    final all = uniqueTransports(collectTransports(trip, schema));

    test('成田特快（3/14）：出發、抵達只寫時間、訂位代號、座位；3/14 的單日頁不再重複列文字', () {
      final express = transportsOnDay(all, DateTime(2027, 3, 14)).single;
      final t = express.transport;
      expect(t.name, startsWith('成田特快'));
      expect(t.departure!.at, DateTime(2027, 3, 14, 14, 30));
      expect(t.departure!.place, '東京車站');
      expect(t.arrival!.at, DateTime(2027, 3, 14, 15, 30));
      expect(t.confirmation, 'NEX-4821');
      expect(t.seat, '7 號車 12A');
      expect(t.luggage, isNotNull);
      final sections = withoutBookedTransports(
        daySections(itinerary, schema, DateTime(2027, 3, 14)),
        schema,
      );
      final rest = sections.singleWhere((s) => s.heading.contains('交通'));
      expect(rest.text, isNot(contains('成田特快')));
      expect(rest.matched, isNot(contains('成田特快')));
    });

    test('沒有訂位的交通（3/12 的文字）照舊顯示，不變成卡片', () {
      expect(transportsOnDay(all, DateTime(2027, 3, 12)), isEmpty);
      final day12 = withoutBookedTransports(
        daySections(itinerary, schema, DateTime(2027, 3, 12)),
        schema,
      );
      expect(
        day12.firstWhere((s) => s.heading.contains('交通')).matched,
        contains('成田機場 → 京成電鐵'),
      );
    });

    test('夜行巴士寫在另一份筆記、跨日：3/16 有，抵達的 3/17 也有', () {
      for (final d in [16, 17]) {
        final bus = transportsOnDay(all, DateTime(2027, 3, d)).single;
        expect(bus.transport.name, startsWith('夜行巴士'));
        expect(bus.transport.confirmation, 'BUS-7788');
      }
      expect(transportsOnDay(all, DateTime(2027, 3, 15)), isEmpty);
    });

    test('出示模式：3/14 有交通卡片，訂位代號用大字', () {
      final cards = buildShowCards(
        date: DateTime(2027, 3, 14),
        stays: const [],
        transports: [for (final t in all) t.transport],
        places: const [],
        sections: const [],
      );
      final card = cards.singleWhere((c) => c.kind == '交通');
      expect(card.entries.singleWhere((e) => e.isCode).value, 'NEX-4821');
    });

    test('訂位代號分享前會被當成隱藏的資料', () {
      expect(confirmationKeys, contains('訂位代號'));
    });
  });

  test('出示模式：3/12 有住宿代碼、引用的景點地址與去程航班；3/15 退房日也列住宿', () {
    final index = VaultLinkIndex(filePaths: ['行程-東京春遊.md', '景點-東京.md']);
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    List<ShowCard> cards(int i) {
      final day = DayItemView(schema.dayItem, days[i]);
      return buildShowCards(
        date: day.date!,
        stays: [
          for (final s in collectStays([itinerary], schema)) s.stay,
        ],
        places: placesOnDay(
          body: DayBody.parse(day.content ?? ''),
          notes: [itinerary, places],
          schema: schema,
          index: index,
        ),
        sections: daySections(itinerary, schema, day.date!),
      );
    }

    final first = cards(0);
    final stay = first.firstWhere((c) => c.kind == '住宿');
    expect(stay.title, startsWith('示範飯店'));
    expect(stay.entries.where((e) => e.isCode).map((e) => e.value), [
      'DEMO-12345',
    ]);
    expect(first.any((c) => c.kind == '景點' && c.title == '淺草寺'), isTrue);
    final flight = first.firstWhere((c) => c.kind == '航班');
    expect(flight.entries.single.value, contains('CI100'));
    expect(cards(3).any((c) => c.kind == '住宿'), isTrue);
  });

  test('整份行程匯出：四天依日期排列、標題在最前面', () {
    final lookup = buildPlaceLookup(
      notes: [itinerary, places],
      schema: schema,
      index: VaultLinkIndex(filePaths: ['行程-東京春遊.md', '景點-東京.md']),
    );
    final text = exportTripText(
      title: itinerary.title,
      days: [
        for (final d in collectCalendarDays([itinerary], schema))
          (
            day: d.view,
            body: DayBody.parse(d.view.content ?? ''),
            sections: daySections(itinerary, schema, d.date),
          ),
      ],
      options: DayExportOptions.family,
      expenseSchema: schema.dayItem.expenses,
      lookup: lookup,
    );
    expect(text.split('\n').first, itinerary.title);
    expect(text, isNot(contains('[[')));
    expect(text.indexOf('2027/03/12'), lessThan(text.indexOf('2027/03/13')));
    expect(text.indexOf('2027/03/14'), lessThan(text.indexOf('2027/03/15')));
    // 區塊全文不重複輸出：只有寫到那一天的項目
    expect('示範飯店（含早餐，已預約）'.allMatches(text).length, lessThan(4));
  });

  test('跨檔案匯出：一天一個檔案的 3/16 可以和東京春遊的四天一起匯出', () {
    final extra = parse('行程-0316加碼一天.md') as ItineraryNote;
    final lookup = buildPlaceLookup(
      notes: [itinerary, extra, places],
      schema: schema,
      index: VaultLinkIndex(
        filePaths: ['行程-東京春遊.md', '行程-0316加碼一天.md', '景點-東京.md'],
      ),
    );
    final all = collectCalendarDays([itinerary, extra], schema);
    expect(all.map((d) => d.note.filePath).toSet(), hasLength(2));
    final text = exportTripText(
      title: '行程',
      days: [
        for (final d in all)
          (
            day: d.view,
            body: DayBody.parse(d.view.content ?? ''),
            sections: daySections(d.note, schema, d.date),
          ),
      ],
      options: DayExportOptions.family,
      expenseSchema: schema.dayItem.expenses,
      lookup: lookup,
    );
    expect(text.indexOf('2027/03/15'), lessThan(text.indexOf('2027/03/16')));
    expect(text, contains('築地場外市場'));
    expect(text, isNot(contains('[[')));
  });

  test('行程導覽：依日期列出五天；3/15 住的青年旅館寫在 3/16 那份', () {
    final notes = [
      for (final f in ['行程-東京春遊.md', '行程-0316加碼一天.md'])
        parse(f) as ItineraryNote,
    ];
    final list = buildDayList(notes, schema);
    expect(
      [for (final g in list.groups) '${g.note.title} ${g.days.length}'],
      ['行程-東京春遊 4', '行程-0316加碼一天 1'],
    );
    expect(
      dayTitles(
        list.groups.first.days.last.view.content!,
        schema.dayItem.expenses,
      ),
      ['退房', '搭 CI101 返台（NRT → TPE）'],
    );
    final night = uniqueStays(
      staysOnNight(collectStays(notes, schema), DateTime(2027, 3, 15)),
    );
    expect(night.single.stay.name, '示範青年旅館');
    expect(night.single.note.filePath, '行程-0316加碼一天.md');
  });

  test('擇一：築地場外市場寫在 3/14 與 3/16，兩邊都找得到對方', () {
    const files = ['行程-東京春遊.md', '行程-0316加碼一天.md', '景點-東京.md'];
    final notes = [for (final f in files) parse(f)];
    final days = collectCalendarDays(notes.whereType<ItineraryNote>(), schema);
    List<int> others(int from) {
      final day = days.firstWhere((d) => d.date.day == from);
      return [
        for (final m in findPickOne(
          notes: notes,
          schema: schema,
          linkIndex: VaultLinkIndex(filePaths: files),
          body: DayBody.parse(day.view.content!),
          index: 0,
          sourcePath: day.note.filePath,
          isCurrent: (d) => d.date == day.date,
        ))
          m.day.date.day,
      ];
    }

    expect(others(14), [16]);
    expect(others(16), [14]);
  });

  test('順延：3/13 午餐預設勾選，延 60 分和 teamLab 重疊，夜景跨午夜不能延', () {
    final trip = parse('行程-東京春遊.md') as ItineraryNote;
    final body = DayBody.parse(
      DayItemView(
        schema.dayItem,
        (trip.data['📋 行程概要'] as List)[1] as Map<String, dynamic>,
      ).content!,
    );
    final day = postponeDay(body, plan: body.plansOf()!.plans.first);
    final tentative = day.items.where((i) => i.tentative).toList();
    expect(tentative.map((i) => i.title), ['午餐']);
    final preview = previewPostpone(
      day,
      picked: {tentative.single.index},
      minutes: 60,
    );
    expect(
      preview.overlaps[tentative.single.index]!.single.title,
      contains('teamLab'),
    );
    final night = day.items.firstWhere((i) => i.title.contains('繞去看夜景'));
    expect(preview.blocked[night.index], contains('午夜'));
  });

  test('改期：3/13 午餐有時間暫定；移到別天連出門提醒一起改；晚餐退回對得到谷根千散步', () {
    final content = _read('$_dir/行程-東京春遊.md');
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    final day13 = DayBody.parse(days[1][SchemaParser.itemContentKey] as String);
    final lunch = day13.blocks.indexWhere((b) => b.body == '午餐');
    expect(
      day13.unitLines(lunch).any((l) => l.trim().endsWith(tentativeMark)),
      isTrue,
    );

    // 3/12 淺草寺移到 3/15，出門提醒一起改到 3/15
    final day12Ref = locateDayAt(
      content: content,
      schema: schema,
      section: '📋 行程概要',
      items: days,
      index: 0,
    )!;
    final day15Ref = locateDayAt(
      content: content,
      schema: schema,
      section: '📋 行程概要',
      items: days,
      index: 3,
    )!;
    final day12Body = DayBody.parse(
      days[0][SchemaParser.itemContentKey] as String,
    );
    final temple = day12Body.blocks.indexWhere(
      (b) => b.wholeWikilink?.endsWith('淺草寺') ?? false,
    );
    final moved = moveUnitInFile(
      content: content,
      schema: schema,
      source: UnitRef(
        day: day12Ref,
        index: temple,
        date: DateTime(2027, 3, 12),
      ),
      target: day15Ref,
      targetDate: DateTime(2027, 3, 15),
    );
    expect(
      moved,
      contains('- [ ] 出門：[[景點-東京#淺草寺]] #出門 📅 2027-03-15 ⏰ 2027-03-15 14:30'),
    );
    final movedBlocks = findDayBlocks(moved, schema);
    expect(dayBodyOf(movedBlocks[0]), isNot(contains('淺草寺')));
    expect(dayBodyOf(movedBlocks[3]), contains('15:30-17:30 [[景點-東京#淺草寺]]'));

    // 3/12 晚餐退回待選對得到谷根千散步
    final notes = [
      itinerary,
      places,
      parse('待選行程/谷根千散步.md'),
      parse('待選行程/川越一日.md'),
    ];
    final index = VaultLinkIndex(
      filePaths: [for (final n in notes) n.filePath],
    );
    final trips = collectWishlist(
      notes: notes,
      schema: schema,
      index: index,
      folder: defaultWishlistFolder,
    );
    final placeCandidates = collectPlaceCandidates(
      notes: notes,
      schema: schema,
      index: index,
    );
    final dinner = day12Body.blocks.indexWhere((b) => b.body.startsWith('晚餐'));
    final found = findReturnTrips(
      body: day12Body,
      index: dinner,
      trips: trips,
      places: placeCandidates,
      linkIndex: index,
      sourcePath: itinerary.filePath,
    );
    expect(found.linked, isFalse);
    expect(found.trips.map((t) => t.title), ['谷根千散步']);
  });

  group('提供給 AI', () {
    const files = [
      '行程-東京春遊.md',
      '行程-0316加碼一天.md',
      '景點-東京.md',
      '代購清單.md',
      '委託人.md',
      '候選行程-東京.md',
      '待選行程/谷根千散步.md',
      '待選行程/川越一日.md',
    ];
    final data = AiVaultData(
      notes: [for (final f in files) parse(f)],
      contents: {for (final f in files) f: _read('$_dir/$f')},
      schema: schema,
      index: VaultLinkIndex(filePaths: files),
      wishlistFolder: '待選行程',
    );
    AiExport export(List<AiRequest> requests) =>
        buildAiExport(data: data, requests: requests, reminder: aiReminder());

    test('總覽的每個代號都拿得到內容', () {
      final index = export(const [AiIndex()]).text;
      final codes = RegExp(r'k=([0-9a-f]{6})').allMatches(index).toList();
      expect(codes, isNotEmpty);
      for (final m in codes) {
        final result = export([AiCode(m.group(1)!)]);
        expect(result.missing, isEmpty, reason: m.group(0));
      }
    });

    test('3/12–3/16 每天都有；訂房代碼與委託人預設隱藏', () {
      final result = export([
        AiDays(DateTime(2027, 3, 12), DateTime(2027, 3, 16)),
        const AiSection('行程-東京春遊', '🛏️ 住宿'),
        const AiShopping(),
      ]);
      expect(result.missing, isEmpty);
      for (var day = 12; day <= 16; day++) {
        expect(result.text, contains('@@蕉遊 day/2027-03-$day v='));
      }
      expect(result.text, contains('〔已隱藏1〕'));
      expect(result.text, isNot(contains('DEMO-12345')));
      expect(result.text, isNot(contains('小明')));
    });

    test('改一行再套用：只有那幾行不同，隱藏的代碼還在', () {
      final reply =
          export([
                AiDays(DateTime(2027, 3, 12), DateTime(2027, 3, 12)),
                const AiTodos(),
                const AiStays(),
              ]).text
              .replaceFirst('- 15:30-17:30 [[', '- 16:00-18:00 [[')
              .replaceFirst('⏰ 2027-03-12 14:30', '⏰ 2027-03-12 15:00')
              .replaceFirst('取消期限：2027-03-10', '取消期限：2027-03-09');
      final segments = parseAiReply(reply);
      final changes = reviewAiReply(data, segments);
      // 3/16 那份的住宿沒改，不會被選
      final picked = {
        for (final (i, c) in changes.indexed)
          if (c.selectedByDefault) i,
      };
      expect(changes, hasLength(4));
      expect(picked, hasLength(3));
      final updated = buildAiFiles(data, segments, selected: picked).updated;
      final diff = diffLines(
        data.contents['行程-東京春遊.md']!,
        updated['行程-東京春遊.md']!,
      ).where((d) => d.kind != AiDiffKind.same);
      expect(diff, hasLength(6));
      expect(updated.values.single, contains('訂房代碼：DEMO-12345'));
    });
  });

  test('範例說明提到分享連結到蕉遊（Gemini）', () {
    final doc = File('docs/sample-trip.md').readAsStringSync();
    expect(doc, contains('分享到蕉遊'));
    expect(doc, contains('預設的 AI'));
    expect(doc, contains('00-知識庫索引.md'));
    for (final agent in AiAgent.values) {
      expect(doc, contains(agent.label));
    }
    expect(findAiLinkInText('$aiLinkBase#index'), isNotNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';

const _day = '''
- Plan A（有抽到票）：koharanoheya 活動 [[川越#川越王子大飯店]]
  - 場次：13:00 開場/14:00 開演，或 17:00 開場/18:00 開演
- Plan B（沒拿到票）：改去其他地點，以池袋為基地
  - Plan B1（天氣好）：小田原 曽我梅林或秩父
  - Plan B2（下雨）：鉄道博物館
- 住宿 [[池袋#サンシャインシティプリンスホテル]]
''';

void main() {
  planViewTests();
  group('plansOf', () {
    test('解析方案、條件、子方案與共用項目', () {
      final body = DayBody.parse(_day);
      final plans = body.plansOf()!;
      expect(plans.plans.map((p) => p.id), ['A', 'B']);
      expect(plans.plans[0].condition, '有抽到票');
      expect(plans.plans[0].title, startsWith('koharanoheya'));
      expect(plans.plans[0].status, PlanStatus.open);
      expect(plans.plans[1].subPlans.map((p) => p.id), ['B1', 'B2']);
      expect(plans.plans[1].subPlans[1].condition, '下雨');
      expect(plans.sharedIndexes, [5]);
      expect(body.planEnd(plans.plans[1]), 5);
    });

    test('寫法：半形括號、小寫、空白分隔、全形冒號', () {
      final body = DayBody.parse('- plan a(晴):去海邊\n- PLAN b 在家\n- Plan C：\n');
      final plans = body.plansOf()!.plans;
      expect(plans.map((p) => p.id), ['A', 'B', 'C']);
      expect(plans[0].condition, '晴');
      expect(plans[0].title, '去海邊');
      expect(plans[1].title, '在家');
      expect(plans[2].title, '');
    });

    test('少於兩個方案不啟用；Planning、沒有代號不是方案', () {
      expect(DayBody.parse('- Plan A：只有一個\n- 午餐').plansOf(), isNull);
      expect(DayBody.parse('- Planning 住宿\n- Plan 住宿\n- 午餐').plansOf(), isNull);
      expect(DayBody.parse('- 09:00 早餐\n- 10:00 景點').plansOf(), isNull);
      expect(DayBody.parse('').plansOf(), isNull);
    });

    test('重複的代號只認第一個；更深一層的 Plan 當一般項目', () {
      final body = DayBody.parse(
        '- Plan A：一\n- Plan A：重複\n- Plan B：二\n'
        '  - Plan B1：子\n    - Plan B1a：太深\n',
      );
      final plans = body.plansOf()!;
      expect(plans.plans.map((p) => p.id), ['A', 'B']);
      expect(plans.sharedIndexes, [1]);
      expect(plans.plans[1].subPlans.map((p) => p.id), ['B1']);
    });

    test('tab 縮排與 Plan 前面的核取方塊', () {
      final body = DayBody.parse(
        '- [x] Plan A：一\n\t- 內容\n- [ ] Plan B：二\n\t- Plan B1：子\n',
      );
      final plans = body.plansOf()!.plans;
      expect(plans[0].adopted, isTrue);
      expect(plans[0].title, '一');
      expect(plans[1].adopted, isFalse);
      expect(plans[1].subPlans.single.id, 'B1');
    });

    test('planContent：拿掉縮排的方案內容', () {
      final body = DayBody.parse(_day);
      final b = body.plansOf()!.plans[1];
      expect(
        body.planContent(b),
        '- Plan B1（天氣好）：小田原 曽我梅林或秩父\n- Plan B2（下雨）：鉄道博物館',
      );
    });
  });

  group('adoptPlan / clearAdoption', () {
    test('採用只改那一行，取消後逐字還原', () {
      final body = DayBody.parse(_day);
      final adopted = body.adoptPlan(0);
      final lines = adopted.toText().split('\n');
      expect(lines[0], startsWith('- [x] Plan A（有抽到票）：'));
      expect(lines.sublist(1), _day.split('\n').sublist(1));
      expect(adopted.plansOf()!.plans[0].adopted, isTrue);
      expect(adopted.clearAdoption(0).toText(), _day);
    });

    test('同一層只能有一個採用；子方案獨立', () {
      var body = DayBody.parse(_day).adoptPlan(0);
      body = body.adoptPlan(2);
      var plans = body.plansOf()!.plans;
      expect(plans.map((p) => p.adopted), [false, true]);
      expect(body.toText().split('\n')[0], startsWith('- Plan A'));
      body = body.adoptPlan(3);
      plans = body.plansOf()!.plans;
      expect(plans[1].adopted, isTrue);
      expect(plans[1].subPlans.map((p) => p.adopted), [true, false]);
      body = body.adoptPlan(4);
      expect(body.plansOf()!.plans[1].subPlans.map((p) => p.adopted), [
        false,
        true,
      ]);
    });

    test('原本寫了 [ ] 的行改成 [x]；不是方案的行不動', () {
      final body = DayBody.parse('- [ ] Plan A：一\n- Plan B：二\n- 住宿');
      expect(body.adoptPlan(0).toText(), '- [x] Plan A：一\n- Plan B：二\n- 住宿');
      expect(identical(body.adoptPlan(2), body), isTrue);
      expect(identical(body.clearAdoption(1), body), isTrue);
    });

    test('保留縮排、空行與 CRLF 以外的行', () {
      const text = '\n- Plan A：一\n\n  - 內容\n\n- Plan B：二\n';
      final body = DayBody.parse(text);
      expect(body.adoptPlan(2).clearAdoption(2).toText(), text);
    });
  });
}

void planViewTests() {
  group('planView', () {
    const text =
        '- 08:00 早餐\n- Plan A：一\n  - 13:00 入場\n    - 說明\n'
        '- Plan B：二\n  - 14:00 博物館\n  - Plan B1：晴\n    - 15:00 梅林\n'
        '- 住宿\n';
    test('共用項目加方案內容，拿掉方案那一層縮排，origin 對回原位置', () {
      final body = DayBody.parse(text);
      final plans = body.plansOf()!.plans;
      final view = body.planView(plans[0]);
      expect(view.body.blocks.map((b) => b.lines.single), [
        '- 08:00 早餐',
        '- 住宿',
        '- 13:00 入場',
        '  - 說明',
      ]);
      expect(view.origin, [0, 8, 2, 3]);
      expect(view.body.blocks[2].time, isNotNull);
    });

    test('選了子方案：方案的其他內容加子方案的內容，不列其他子方案', () {
      final body = DayBody.parse(text);
      final b = body.plansOf()!.plans[1];
      final all = body.planView(b).body.blocks.map((x) => x.lines.single);
      expect(all, contains('- Plan B1：晴'));
      final sub = body.planView(b, sub: b.subPlans.single);
      final lines = sub.body.blocks.map((x) => x.lines.single).toList();
      expect(lines, ['- 08:00 早餐', '- 住宿', '- 14:00 博物館', '- 15:00 梅林']);
      expect(sub.origin, [0, 8, 5, 7]);
    });
  });
}

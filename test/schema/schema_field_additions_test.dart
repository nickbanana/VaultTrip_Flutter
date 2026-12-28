import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/schema_field_additions.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';

/// 舊版 schema（沒有公休）補上內建新增的欄位
void main() {
  final builtInText = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final builtIn = SchemaLoader().parse(builtInText);

  /// 內建 schema 拿掉公休的欄位與角色，就是舊版
  String oldVersion(String text) => text
      .replaceFirst('      closed_days: 公休\n', '')
      .replaceFirst(RegExp(r'      # 公休日：[\s\S]*?        type: text\n'), '');

  test('內建 schema 沒缺欄位', () {
    expect(missingPlaceFields(builtIn, builtIn), isEmpty);
  });

  test('舊 schema 缺公休；補上後欄位在備註前、角色生效、其餘一字不動', () {
    final old = oldVersion(builtInText);
    expect(old, isNot(contains('公休')));
    final user = SchemaLoader().parse(old);
    final missing = missingPlaceFields(user, builtIn);
    expect(missing.map((f) => f.label), ['公休']);

    final out = addPlaceFieldsToSchemaText(old, missing, builtIn);
    final after = SchemaLoader().parse(out);
    expect(after.placeItem.fields.map((f) => f.label).toList(), [
      '網址', '地址', '經緯度', '地圖ID', '預算', '已預約', '公休', '備註', //
    ]);
    expect(after.placeItem.roles[ItemRole.closedDays], ['公休']);
    // 原本的每一行都還在（只增不改），也不再缺
    for (final line in old.split('\n')) {
      expect(out, contains(line));
    }
    expect(missingPlaceFields(after, builtIn), isEmpty);
    // 再補一次沒有變動
    expect(addPlaceFieldsToSchemaText(out, const [], builtIn), out);
  });

  test('使用者改過的標籤、CRLF 保留', () {
    final old = oldVersion(
      builtInText,
    ).replaceFirst('label: 預算', 'label: 花費').replaceAll('\n', '\r\n');
    final user = SchemaLoader().parse(old);
    final out = addPlaceFieldsToSchemaText(
      old,
      missingPlaceFields(user, builtIn),
      builtIn,
    );
    expect(out, contains('label: 花費'));
    expect(out.replaceAll('\r\n', '').contains('\n'), isFalse);
    expect(SchemaLoader().parse(out).placeItem.roles[ItemRole.closedDays], [
      '公休',
    ]);
  });

  test('使用者已自己加了同標籤的欄位就不算缺', () {
    final user = SchemaLoader().parse(
      oldVersion(builtInText).replaceFirst(
        '      # 備註永遠是最後一個欄位',
        '      - label: 公休\n        key: closed\n        type: text\n      # 備註永遠是最後一個欄位',
      ),
    );
    expect(missingPlaceFields(user, builtIn), isEmpty);
  });

  test('看不懂的寫法丟例外、不改', () {
    const flow =
        'schema_version: 1\nitems:\n  place_item: {header: "### {名}"}\n';
    expect(
      () => addPlaceFieldsToSchemaText(
        flow,
        builtIn.placeItem.fields.take(1).toList(),
        builtIn,
      ),
      throwsA(isA<SchemaPatchException>()),
    );
  });
}

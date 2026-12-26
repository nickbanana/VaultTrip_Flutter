import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/storage/new_note.dart';

import 'support/fakes.dart';
import 'support/sync_vault.dart';

VaultSchema _with(String folders) =>
    SchemaLoader().parse('$builtInSchemaSource\nfolders:\n$folders');

void main() {
  group('schema 的 folders', () {
    test('內建沒有設定；可以只寫一部分，結尾的「/」不算', () {
      for (final kind in NoteFolderKind.values) {
        expect(builtInSchema.folders.of(kind), isNull);
      }
      final folders = _with('  itinerary: "行程/"\n  places: ""\n').folders;
      expect(folders.itinerary, '行程');
      expect(folders.places, '');
      expect(folders.wishlist, isNull);
    });

    test('跳出旅途、隱藏的資料夾與不能用的字：報錯', () {
      for (final bad in [
        '../外面',
        '行程/../..',
        '/行程',
        'C:/行程',
        r'a\\b',
        '.vault_trip',
        'a//b',
      ]) {
        expect(
          () => _with('  places: "$bad"\n'),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              startsWith('folders.places'),
            ),
          ),
          reason: bad,
        );
      }
      expect(() => _with('  wishlist: ""\n'), throwsFormatException);
    });

    test('寫進 schema.yml：沒有就補上，再改只動那個值；CRLF 不變', () {
      final crlf = builtInSchemaSource
          .replaceAll('\r\n', '\n')
          .replaceAll('\n', '\r\n');
      final first = setNoteFolder(crlf, NoteFolderKind.places, '景點/');
      expect(first, contains('folders:\r\n  places: "景點"'));
      expect(first.replaceAll('\r\n', ''), isNot(contains('\n')));
      final second = setNoteFolder(first, NoteFolderKind.itinerary, '');
      final third = setNoteFolder(second, NoteFolderKind.places, '地點');
      final folders = SchemaLoader().parse(third).folders;
      expect((folders.itinerary, folders.places), ('', '地點'));
      expect(third.replaceFirst('"地點"', '"景點"'), second);
      expect(
        () => setNoteFolder(crlf, NoteFolderKind.places, '../x'),
        throwsA(isA<SchemaPatchException>()),
      );
    });
  });

  group('放哪裡', () {
    ItineraryNote note(String path, List<int> days) =>
        SchemaParser(builtInSchema).parse(
              filePath: path,
              content:
                  '## 📋 行程概要\n\n'
                  '${[for (final d in days) '### 📆 2027/02/$d（日）\n\n- 甲\n'].join('\n')}',
            )
            as ItineraryNote;

    test('行程：schema 寫的優先，沒寫就和日期最近的同一個資料夾', () {
      final notes = [
        note('a/19.md', [19]),
        note('b/25.md', [25]),
      ];
      String folder(VaultSchema schema, int day) => folderForItinerary(
        schema,
        nearestItinerary(notes, schema, DateTime(2027, 2, day)),
      );
      expect(folder(builtInSchema, 20), 'a');
      expect(folder(builtInSchema, 24), 'b');
      expect(folder(_with('  itinerary: "行程"\n'), 24), '行程');
      expect(folder(_with('  itinerary: ""\n'), 24), '');
      expect(folderForItinerary(builtInSchema, null), '');
      expect(folderForItinerary(builtInSchema, note('頂.md', [1])), '');
    });

    test('景點清單：schema 優先，否則照原本的判斷', () {
      String folder(VaultSchema schema, List<String> lists, bool exists) =>
          folderForPlaceList(schema, lists, defaultDirectoryExists: exists);
      expect(folder(builtInSchema, ['x/a.md', 'x/b.md', 'c.md'], true), 'x');
      expect(folder(builtInSchema, [], true), '04_景點筆記');
      expect(folder(builtInSchema, [], false), '');
      expect(folder(_with('  places: "景點"\n'), ['x/a.md'], true), '景點');
    });

    test('待選行程：schema、手機上選的、名稱符合的', () {
      expect(effectiveWishlistFolder('手機', ['待選行程'], fromSchema: '設定'), '設定');
      expect(effectiveWishlistFolder('手機', ['待選行程']), '手機');
    });

    test('新的一天要不要自己一個檔案：看現有的習慣', () {
      final one = note('a.md', [1]), many = note('b.md', [2, 3]);
      expect(newDayGetsOwnFile([]), isTrue);
      expect(newDayGetsOwnFile([one, one, many]), isTrue);
      expect(newDayGetsOwnFile([one, many]), isFalse);
      expect(newDayGetsOwnFile([many]), isFalse);
    });
  });

  test('建立行程筆記：區塊齊全、代購除外，認得是行程；同名加數字不覆蓋', () async {
    final vault = await Directory.systemTemp.createTemp('vault_trip_new_note');
    addTearDown(() => vault.delete(recursive: true));
    final storage = SyncVaultStorage(vault.path);
    Future<String> create() => createItineraryForDay(
      storage: storage,
      schema: builtInSchema,
      folder: '行程',
      date: DateTime(2027, 2, 21),
    );
    expect(await create(), '行程/行程-0221.md');
    expect(await create(), '行程/行程-02212.md');
    final content = File('${vault.path}/行程/行程-0221.md').readAsStringSync();
    expect(content, startsWith('## 📋 行程概要\n\n### 📆 2027/02/21（日）\n\n## '));
    expect(content, contains('## 🛏️ 住宿\n'));
    expect(content, isNot(contains('代購')));
    final note = SchemaParser(
      builtInSchema,
    ).parse(filePath: 'x.md', content: content);
    expect(note, isA<ItineraryNote>());
    expect((note as ItineraryNote).data['🛏️ 住宿'], isA<String>());
  });
}

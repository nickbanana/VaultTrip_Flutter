import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

void main() {
  late Directory root;
  late IoVaultStorage storage;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('vault_trip_storage_test');
    addTearDown(() => root.delete(recursive: true));
    storage = IoVaultStorage(root.path);
  });

  File file(String relative) =>
      File(p.joinAll([root.path, ...relative.split('/')]));
  void write(String relative, [String content = 'x']) {
    final f = file(relative);
    f.parent.createSync(recursive: true);
    f.writeAsStringSync(content);
  }

  Set<String> paths(List<VaultEntry> entries) =>
      entries.map((e) => e.path).toSet();

  group('normalizeVaultPath', () {
    test('空字串是根目錄；一般路徑原樣；結尾的 / 會去掉', () {
      expect(normalizeVaultPath(''), '');
      expect(normalizeVaultPath('a.md'), 'a.md');
      expect(normalizeVaultPath('行程/D01.md'), '行程/D01.md');
      expect(normalizeVaultPath('行程/'), '行程');
    });

    test('絕對路徑、.、..、空片段、反斜線、空字元都會被拒絕', () {
      for (final bad in [
        '/etc/passwd',
        '../x.md',
        'a/../b.md',
        './a.md',
        'a//b.md',
        r'a\b.md',
        'a\u0000b.md',
        '/',
      ]) {
        expect(() => normalizeVaultPath(bad), throwsArgumentError, reason: bad);
      }
    });

    test('儲存層的每個操作都會先檢查路徑，不能跳出旅途資料夾', () async {
      write('inside.md');
      await expectLater(
        storage.readString('../outside.md'),
        throwsArgumentError,
      );
      await expectLater(storage.exists('/etc/passwd'), throwsArgumentError);
      await expectLater(storage.list('..'), throwsArgumentError);
      await expectLater(
        storage.writeString('../evil.md', 'x'),
        throwsArgumentError,
      );
      await expectLater(
        storage.createIfMissing('../evil.md', 'x'),
        throwsArgumentError,
      );
      expect(File(p.join(root.parent.path, 'evil.md')).existsSync(), isFalse);
    });
  });

  group('讀取與列出', () {
    test('exists / isDirectory', () async {
      write('行程/D01.md');
      expect(await storage.exists('行程/D01.md'), isTrue);
      expect(await storage.exists('行程'), isTrue);
      expect(await storage.exists('不存在.md'), isFalse);
      expect(await storage.isDirectory('行程'), isTrue);
      expect(await storage.isDirectory('行程/D01.md'), isFalse);
      expect(await storage.isDirectory(''), isTrue);
    });

    test('list：只列直接子項目（含隱藏），路徑相對且以 / 分隔', () async {
      write('a.md');
      write('.hidden.md');
      write('行程/D01.md');
      write('行程/細項/x.md');
      write('.stversions/old.md');

      final entries = await storage.list('');
      expect(paths(entries), {'a.md', '.hidden.md', '行程', '.stversions'});
      expect(entries.firstWhere((e) => e.path == '行程').isDirectory, isTrue);
      expect(entries.firstWhere((e) => e.path == 'a.md').isDirectory, isFalse);
      expect(
        entries.firstWhere((e) => e.path == '.hidden.md').isHidden,
        isTrue,
      );

      final sub = await storage.list('行程');
      expect(paths(sub), {'行程/D01.md', '行程/細項'});
      expect(sub.firstWhere((e) => e.path == '行程/D01.md').name, 'D01.md');
    });

    test('list / listFilesRecursive：資料夾不存在時回傳空清單', () async {
      expect(await storage.list('沒有'), isEmpty);
      expect(await storage.listFilesRecursive('沒有'), isEmpty);
    });

    test('listFilesRecursive：只回傳檔案（含隱藏），路徑相對', () async {
      write('a.md');
      write('行程/D01.md');
      write('行程/細項/x.md');
      write('.stversions/old.md');
      Directory(p.join(root.path, '空資料夾')).createSync();

      expect(paths(await storage.listFilesRecursive()), {
        'a.md',
        '行程/D01.md',
        '行程/細項/x.md',
        '.stversions/old.md',
      });
      expect(paths(await storage.listFilesRecursive('行程')), {
        '行程/D01.md',
        '行程/細項/x.md',
      });
    });

    test('readString / readStringIfExists', () async {
      write('a.md', '內容');
      expect(await storage.readString('a.md'), '內容');
      expect(await storage.readStringIfExists('a.md'), '內容');
      expect(await storage.readStringIfExists('沒有.md'), isNull);
    });

    test('readString：檔案不存在時丟出 notFound', () async {
      await expectLater(
        storage.readString('沒有.md'),
        throwsA(
          isA<VaultStorageException>()
              .having((e) => e.isNotFound, 'isNotFound', isTrue)
              .having((e) => e.path, 'path', '沒有.md'),
        ),
      );
    });

    test('stat：大小與修改時間；不存在時為 null', () async {
      write('a.md', 'abc');
      final stat = await storage.stat('a.md');
      expect(stat, isNotNull);
      expect(stat!.size, 3);
      expect(
        DateTime.now().difference(stat.modified).inMinutes.abs(),
        lessThan(5),
      );
      expect(await storage.stat('沒有.md'), isNull);
    });
  });

  group('位元組', () {
    final bytes = Uint8List.fromList([0xFF, 0xD8, 0x00, 0x80]);

    test('建立缺少的資料夾、讀回相同內容', () async {
      expect(await storage.createBytesIfMissing('附件/代購/a.jpg', bytes), isTrue);
      expect(await storage.readBytes('附件/代購/a.jpg'), bytes);
    });

    test('已存在不覆蓋', () async {
      await storage.createBytesIfMissing('a.jpg', bytes);
      expect(
        await storage.createBytesIfMissing('a.jpg', Uint8List.fromList([1])),
        isFalse,
      );
      expect(await storage.readBytes('a.jpg'), bytes);
    });

    test('不存在時丟出 notFound', () async {
      await expectLater(
        storage.readBytes('沒有.jpg'),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isNotFound,
            'isNotFound',
            isTrue,
          ),
        ),
      );
    });
  });

  group('寫入', () {
    test('createIfMissing：建立（含上層資料夾）；已存在時不覆蓋', () async {
      expect(await storage.createIfMissing('新/子/a.md', 'first'), isTrue);
      expect(file('新/子/a.md').readAsStringSync(), 'first');

      expect(await storage.createIfMissing('新/子/a.md', 'second'), isFalse);
      expect(file('新/子/a.md').readAsStringSync(), 'first');
    });

    test('writeString：建立與覆蓋，且不留下暫存檔', () async {
      await storage.writeString('行程/a.md', 'v1');
      expect(file('行程/a.md').readAsStringSync(), 'v1');

      await storage.writeString('行程/a.md', 'v2');
      expect(file('行程/a.md').readAsStringSync(), 'v2');

      final names = Directory(
        p.join(root.path, '行程'),
      ).listSync().map((e) => p.basename(e.path)).toList();
      expect(names, ['a.md']);
    });

    test('writeString：寫不進去時丟出 VaultStorageException，且不留下暫存檔', () async {
      write('a.md'); // a.md 是檔案，不能當資料夾
      await expectLater(
        storage.writeString('a.md/b.md', 'x'),
        throwsA(isA<VaultStorageException>()),
      );
      expect(root.listSync().map((e) => p.basename(e.path)).toList(), ['a.md']);
    });

    test('中文與換行內容原樣寫回', () async {
      const text = '### 淺草寺\n- 備註：好玩\n\n\n## 下一段\n';
      await storage.writeString('a.md', text);
      expect(await storage.readString('a.md'), text);
    });
  });

  group('NoVaultStorage', () {
    const none = NoVaultStorage();

    test('沒有任何內容', () async {
      expect(await none.exists('a.md'), isFalse);
      expect(await none.list(''), isEmpty);
      expect(await none.listFilesRecursive(), isEmpty);
      expect(await none.readStringIfExists('a.md'), isNull);
      expect(await none.stat('a.md'), isNull);
    });

    test('讀取與寫入會丟出 notFound，不會悄悄成功', () async {
      await expectLater(
        none.readString('a.md'),
        throwsA(
          isA<VaultStorageException>().having((e) => e.isNotFound, 'nf', true),
        ),
      );
      await expectLater(
        none.writeString('a.md', 'x'),
        throwsA(isA<VaultStorageException>()),
      );
      await expectLater(
        none.createIfMissing('a.md', 'x'),
        throwsA(isA<VaultStorageException>()),
      );
    });
  });
}

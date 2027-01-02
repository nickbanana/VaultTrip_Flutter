import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/storage/guarded_saf_storage.dart';
import 'package:vault_trip/services/storage/saf_vault_storage.dart';
import 'package:vault_trip/services/storage/save_journal.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

const _tree = 'content://test/tree/a';
const _old = '- [ ] 退熱貼\n';
const _new = '- [x] 退熱貼\n- [ ] 眼藥水\n';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(safChannelName);

  late Directory journalDir;
  late Map<String, Uint8List> files;

  /// 下次寫入只寫這麼多位元組就中斷；null 是正常寫完
  int? cutAt;
  var denyAll = false;

  Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));
  String? text(String path) =>
      files[path] == null ? null : utf8.decode(files[path]!);
  List<FileSystemEntity> journal() =>
      journalDir.existsSync() ? journalDir.listSync() : [];

  /// 重新開 App：新的儲存層與紀錄，共用同一個私有資料夾
  GuardedSafStorage open([String tree = _tree]) => GuardedSafStorage(
    SafVaultStorage(tree),
    SaveJournal(() async => journalDir),
  );

  setUp(() {
    journalDir = Directory.systemTemp.createTempSync('vt_journal');
    files = {'a.md': bytes(_old)};
    cutAt = null;
    denyAll = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (denyAll) throw PlatformException(code: 'permission');
          final args = call.arguments as Map;
          final path = args['path'] as String;
          switch (call.method) {
            case 'read':
              return files[path] ?? (throw PlatformException(code: 'notFound'));
            case 'stat':
              final f = files[path];
              return f == null
                  ? null
                  : {'isDir': false, 'modified': 1, 'size': f.length};
            case 'write':
              if (args['createOnly'] == true && files.containsKey(path)) {
                return false;
              }
              final data = args['bytes'] as Uint8List;
              final cut = cutAt;
              if (cut == null) {
                files[path] = data;
                return true;
              }
              cutAt = null;
              files[path] = Uint8List.sublistView(data, 0, cut);
              throw PlatformException(code: 'io', message: '中斷');
            default:
              return <Object?>[];
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    journalDir.deleteSync(recursive: true);
  });

  /// 留下一次寫到第 [cut] 個位元組就中斷的存檔
  Future<void> interrupt(int cut) async {
    cutAt = cut;
    await expectLater(
      open().writeString('a.md', _new),
      throwsA(isA<VaultStorageException>()),
    );
    expect(journal(), hasLength(1));
  }

  test('正常存檔：寫入新內容，不留副本', () async {
    await open().writeString('a.md', _new);
    expect(text('a.md'), _new);
    expect(journal(), isEmpty);
  });

  // 7 落在「退」這個字的中間：剩下的不是有效的 UTF-8，仍要能復原
  for (final cut in [0, 7, 12]) {
    test('存檔寫到第 $cut 個位元組就中斷：下次讀取時補完', () async {
      await interrupt(cut);
      expect(await open().readString('a.md'), _new);
      expect(text('a.md'), _new);
      expect(journal(), isEmpty);
    });
  }

  test('讀圖片、存圖片之前也先補完沒存完的筆記', () async {
    await interrupt(7);
    expect(await open().readBytes('a.md'), bytes(_new));

    files['a.md'] = bytes(_old);
    await interrupt(7);
    final image = Uint8List.fromList([0xFF, 0xD8]);
    expect(await open().createBytesIfMissing('b.jpg', image), isTrue);
    expect(text('a.md'), _new);
    expect(files['b.jpg'], image);
  });

  test('存檔其實寫完了：檔案不動，刪掉副本', () async {
    await interrupt(bytes(_new).length);
    expect(await open().readString('a.md'), _new);
    expect(files.keys, ['a.md']);
    expect(journal(), isEmpty);
  });

  test('中斷後檔案有其他改動：檔案不動，副本移到備份資料夾', () async {
    await interrupt(0);
    files['a.md'] = bytes('在 Obsidian 改過\n');
    expect(await open().readString('a.md'), '在 Obsidian 改過\n');
    final backup = files.keys.singleWhere((k) => k != 'a.md');
    expect(
      backup,
      matches(RegExp(r'^\.vault_trip/backups/\d{8}-\d{6}-unfinished/a\.md$')),
    );
    expect(text(backup), _new);
    expect(journal(), isEmpty);
  });

  test('中斷後檔案被刪除：不重新建立，副本移到備份資料夾', () async {
    await interrupt(0);
    files.remove('a.md');
    expect(await open().readStringIfExists('a.md'), isNull);
    expect(files.keys.single, endsWith('-unfinished/a.md'));
    expect(journal(), isEmpty);
  });

  test('同一次開啟期間存檔失敗：下一次讀取就先補完', () async {
    final storage = open();
    cutAt = 5;
    await expectLater(
      storage.writeString('a.md', _new),
      throwsA(isA<VaultStorageException>()),
    );
    expect(await storage.readString('a.md'), _new);
    await storage.writeString('a.md', _old);
    expect(text('a.md'), _old);
    expect(journal(), isEmpty);
  });

  test('還沒復原的檔案不能直接覆蓋，副本要留著', () async {
    await interrupt(5);
    await expectLater(
      open().writeString('a.md', '根據壞掉的檔案算出來的內容'),
      throwsA(isA<VaultStorageException>()),
    );
    expect(files['a.md'], hasLength(5));
    expect(await open().readString('a.md'), _new);
  });

  test('暫時沒有權限：副本留著，之後再復原', () async {
    await interrupt(5);
    final storage = open();
    denyAll = true;
    await expectLater(
      storage.readString('a.md'),
      throwsA(isA<VaultStorageException>()),
    );
    expect(journal(), hasLength(1));
    denyAll = false;
    expect(await storage.readString('a.md'), _new);
    expect(journal(), isEmpty);
  });

  test('留不下副本就不存檔，原檔保持完整', () async {
    final blocked = File('${journalDir.path}/blocked')..writeAsStringSync('');
    final storage = GuardedSafStorage(
      SafVaultStorage(_tree),
      SaveJournal(() async => Directory(blocked.path)),
    );
    await expectLater(
      storage.writeString('a.md', _new),
      throwsA(isA<VaultStorageException>()),
    );
    expect(text('a.md'), _old);
  });

  test('別的旅途資料夾的副本不處理', () async {
    await interrupt(5);
    await open('content://test/tree/b').stat('a.md');
    expect(files['a.md'], hasLength(5));
    expect(journal(), hasLength(1));
  });

  test('同時存兩次：依序寫入，最後一次為準，不留副本', () async {
    final storage = open();
    await Future.wait([
      storage.writeString('a.md', '第一次'),
      storage.writeString('a.md', '第二次'),
    ]);
    expect(text('a.md'), '第二次');
    expect(journal(), isEmpty);
  });
}

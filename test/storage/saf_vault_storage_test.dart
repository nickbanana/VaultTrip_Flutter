import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/storage/saf_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_location.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

const _tree =
    'content://com.android.externalstorage.documents/tree/primary%3AObsidian_Vault%2F2027_Japan_Travel';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('位置字串', () {
    test('SAF tree URI 轉成給人看的文字與資料夾名稱', () {
      expect(isSafLocation(_tree), isTrue);
      expect(
        vaultLocationLabel(_tree),
        '內部儲存空間/Obsidian_Vault/2027_Japan_Travel',
      );
      expect(vaultLocationName(_tree), '2027_Japan_Travel');
    });

    test('一般路徑原樣保留', () {
      expect(isSafLocation(r'C:\trips\japan'), isFalse);
      expect(vaultLocationLabel(r'C:\trips\japan'), r'C:\trips\japan');
      expect(vaultLocationName(r'C:\trips\japan'), 'japan');
      expect(vaultLocationName('/home/me/japan'), 'japan');
    });

    test('SD 卡的 volume id 直接顯示', () {
      const sd =
          'content://com.android.externalstorage.documents/tree/1A2B-3C4D%3ATrips';
      expect(vaultLocationLabel(sd), '1A2B-3C4D/Trips');
    });
  });

  group('SafVaultStorage（以假的 channel 驗證參數與錯誤對應）', () {
    const channel = MethodChannel(safChannelName);
    final calls = <MethodCall>[];
    Object? Function(MethodCall call) handler = (_) => null;

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return handler(call);
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final storage = SafVaultStorage(_tree);

    test('list 把原生回傳的項目轉成 VaultEntry', () async {
      handler = (_) => [
        {'path': '01_行程/D01.md', 'isDir': false},
        {'path': '01_行程/備份', 'isDir': true},
      ];
      final entries = await storage.list('01_行程');
      expect(entries, [
        const VaultEntry(path: '01_行程/D01.md', isDirectory: false),
        const VaultEntry(path: '01_行程/備份', isDirectory: true),
      ]);
      expect(calls.single.method, 'list');
      expect(calls.single.arguments, {'tree': _tree, 'path': '01_行程'});
    });

    test('listFilesRecursive 傳遞 includeHidden', () async {
      handler = (_) => <Object?>[];
      await storage.listFilesRecursive('', false);
      expect(calls.single.arguments['includeHidden'], false);
    });

    test('readString 以 UTF-8 解碼；找不到時是 notFound', () async {
      handler = (call) => Uint8List.fromList(utf8.encode('## 行程'));
      expect(await storage.readString('a.md'), '## 行程');

      handler = (call) =>
          throw PlatformException(code: 'notFound', message: '找不到：a.md');
      await expectLater(
        storage.readString('a.md'),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isNotFound,
            'isNotFound',
            isTrue,
          ),
        ),
      );
      expect(await storage.readStringIfExists('a.md'), isNull);
    });

    test('其他錯誤是一般 io 錯誤，不會被當成不存在', () async {
      handler = (call) =>
          throw PlatformException(code: 'permission', message: 'denied');
      await expectLater(
        storage.readStringIfExists('a.md'),
        throwsA(
          isA<VaultStorageException>().having(
            (e) => e.isNotFound,
            'isNotFound',
            isFalse,
          ),
        ),
      );
    });

    test('createIfMissing 以 createOnly 寫入，回傳原生結果', () async {
      handler = (call) => false;
      expect(await storage.createIfMissing('schema.yml', 'x'), isFalse);
      final args = calls.single.arguments as Map;
      expect(args['createOnly'], true);
      expect(utf8.decode(args['bytes'] as Uint8List), 'x');
    });

    test('createBytesIfMissing 原樣送出位元組，不覆蓋', () async {
      handler = (call) => false;
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0x00, 0x80]);
      expect(await storage.createBytesIfMissing('a/b.jpg', bytes), isFalse);
      expect(calls.single.method, 'write');
      final args = calls.single.arguments as Map;
      expect(args['createOnly'], true);
      expect(args['bytes'], bytes);
    });

    test('writeString 允許覆蓋', () async {
      handler = (call) => true;
      await storage.writeString('a/b.md', '內容');
      final args = calls.single.arguments as Map;
      expect(args['createOnly'], false);
      expect(args['path'], 'a/b.md');
      expect(utf8.decode(args['bytes'] as Uint8List), '內容');
    });

    test('stat：不存在或是資料夾回傳 null，檔案回傳修改時間與大小', () async {
      handler = (_) => null;
      expect(await storage.stat('a.md'), isNull);

      handler = (_) => {'isDir': true, 'modified': 1, 'size': 0};
      expect(await storage.stat('01_行程'), isNull);
      expect(await storage.isDirectory('01_行程'), isTrue);

      handler = (_) => {'isDir': false, 'modified': 1700000000000, 'size': 12};
      final stat = await storage.stat('a.md');
      expect(stat!.size, 12);
      expect(stat.modified, DateTime.fromMillisecondsSinceEpoch(1700000000000));
    });

    test('路徑不合法時不會呼叫原生', () async {
      expect(() => storage.readString('../x.md'), throwsArgumentError);
      expect(calls, isEmpty);
    });
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/images/image_files.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

void main() {
  late IoVaultStorage storage;
  final now = DateTime(2027, 1, 2, 15, 30, 12);
  final a = Uint8List.fromList([0xFF, 1]);
  final b = Uint8List.fromList([0xFF, 2]);

  setUp(() {
    final root = Directory.systemTemp.createTempSync('vault_trip_images');
    addTearDown(() => root.deleteSync(recursive: true));
    storage = IoVaultStorage(root.path);
  });

  Future<List<String>> save(String name, List<Uint8List> images) => saveImages(
    storage: storage,
    folder: shoppingImageFolder,
    name: name,
    images: images,
    now: now,
  );

  test('檔名是品名加時間，同一秒的加數字；順序不變', () async {
    final paths = await save('退熱貼', [a, b]);
    expect(paths, [
      '附件/代購/退熱貼-20270102-153012.jpg',
      '附件/代購/退熱貼-20270102-153012-2.jpg',
    ]);
    expect(await storage.readBytes(paths[0]), a);
    expect(await storage.readBytes(paths[1]), b);
  });

  test('已有同名檔案：不覆蓋，換下一個數字', () async {
    const taken = '附件/代購/退熱貼-20270102-153012.jpg';
    await storage.createBytesIfMissing(taken, a);
    expect(await save('退熱貼', [b]), ['附件/代購/退熱貼-20270102-153012-2.jpg']);
    expect(await storage.readBytes(taken), a);
  });

  test('品名有特殊字元：寫成連結仍讀得回同一個路徑', () async {
    const name = '[A]|B#1/2';
    final path = (await save(name, [a])).single;
    expect(path, '附件/代購/${safeFileStem(name)}-20270102-153012.jpg');
    expect(parseLinktext(path).path, path);
  });

  test('資料夾放 .nomedia，手機相簿不列出這些圖；已有的不動', () async {
    await save('退熱貼', [a]);
    const marker = '附件/代購/.nomedia';
    expect(await storage.readBytes(marker), isEmpty);

    await storage.writeString(marker, 'x');
    await save('護手霜', [a]);
    expect(await storage.readString(marker), 'x');
  });

  test('.nomedia 寫不進去：圖片照樣存', () async {
    storage = _NoMarker(storage.rootPath);
    expect(await save('退熱貼', [a]), ['附件/代購/退熱貼-20270102-153012.jpg']);
  });
}

class _NoMarker extends IoVaultStorage {
  const _NoMarker(super.rootPath);

  @override
  Future<bool> createBytesIfMissing(String path, Uint8List bytes) async =>
      path.endsWith('.nomedia')
      ? throw const FileSystemException('不能建立')
      : super.createBytesIfMissing(path, bytes);
}

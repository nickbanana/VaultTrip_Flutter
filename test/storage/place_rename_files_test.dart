import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/itinerary/place_rename.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/migration_backup.dart';
import 'package:vault_trip/services/storage/place_rename_files.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';

import '../support/fakes.dart';

final _schema = builtInSchema;
final _nameKey = _schema.placeItem.headerKeys.first;

/// 寫 [failing] 時失敗
class _FailOn extends IoVaultStorage {
  final String failing;
  const _FailOn(super.rootPath, this.failing);

  @override
  Future<void> writeString(String path, String content) => path == failing
      ? Future.error(VaultStorageException(path, '沒有寫入權限'))
      : super.writeString(path, content);
}

void main() {
  group('rewritePlaceLinks', () {
    final index = VaultLinkIndex(
      filePaths: ['景點-東京.md', '景點-大阪.md', '行程.md', 'a/同名.md', 'b/同名.md'],
    );
    String rewrite(
      String content, {
      String source = '行程.md',
      String path = '景點-東京.md',
      String from = '淺草寺',
      String to = '雷門',
    }) => rewritePlaceLinks(
      content,
      sourcePath: source,
      index: index,
      listPath: path,
      oldName: from,
      newName: to,
    ).content;

    test('連結、舊名當顯示文字、自訂顯示文字、嵌入', () {
      expect(rewrite('- 09:00 [[景點-東京#淺草寺]]'), '- 09:00 [[景點-東京#雷門]]');
      expect(rewrite('[[景點-東京#淺草寺|淺草寺]]'), '[[景點-東京#雷門|雷門]]');
      expect(rewrite('[[景點-東京#淺草寺|拜拜]]'), '[[景點-東京#雷門|拜拜]]');
      expect(rewrite('![[景點-東京.md#淺草寺]]'), '![[景點-東京.md#雷門]]');
    });

    test('表格裡的跳脫豎線保留', () {
      expect(rewrite(r'| [[景點-東京#淺草寺\|淺草寺]] |'), r'| [[景點-東京#雷門\|雷門]] |');
    });

    test('帶區塊的連結只換最後一段', () {
      expect(rewrite('[[景點-東京#🏨 住宿#淺草寺]]'), '[[景點-東京#🏨 住宿#雷門]]');
    });

    test('別的景點、別份清單、整份清單、純文字、區塊代號都不動', () {
      const content =
          '[[景點-東京#淺草寺商店街]] [[景點-大阪#淺草寺]] [[景點-東京]] 淺草寺 [[景點-東京#^淺草寺]]';
      expect(rewrite(content), content);
    });

    test('清單自己裡面的 [[#景點]]', () {
      expect(rewrite('[[#淺草寺]]', source: '景點-東京.md'), '[[#雷門]]');
      expect(rewrite('[[#淺草寺]]'), '[[#淺草寺]]');
    });

    test('同名檔案依連結所在的資料夾判斷', () {
      expect(
        rewrite('[[同名#淺草寺]]', source: 'a/行程.md', path: 'a/同名.md'),
        '[[同名#雷門]]',
      );
      expect(
        rewrite('[[同名#淺草寺]]', source: 'b/行程.md', path: 'a/同名.md'),
        '[[同名#淺草寺]]',
      );
    });

    test('新名稱有連結的特殊字元：換成空格，連結仍然指得到', () {
      expect(
        rewrite('[[景點-東京#淺草寺|淺草寺]]', to: 'A#1 [本館]|東'),
        '[[景點-東京#A 1 本館 東|A 1 本館 東]]',
      );
    });

    test('回傳換了幾個', () {
      final result = rewritePlaceLinks(
        '[[景點-東京#淺草寺]]\r\n[[景點-東京#淺草寺]]\r\n',
        sourcePath: '行程.md',
        index: index,
        listPath: '景點-東京.md',
        oldName: '淺草寺',
        newName: '雷門',
      );
      expect(result.count, 2);
      expect(result.content, '[[景點-東京#雷門]]\r\n[[景點-東京#雷門]]\r\n');
    });
  });

  group('跨檔案', () {
    late Directory vault;
    late IoVaultStorage storage;
    const list = '## 🏨 住宿\n\n\n### 甲\n- 備註：\n\n### 乙\n- 備註：在 [[#甲]] 旁邊\n';

    File file(String path) => File('${vault.path}/$path');
    void write(String path, String content) => file(path)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
    String read(String path) => file(path).readAsStringSync();

    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_rename_test');
      addTearDown(() => vault.delete(recursive: true));
      storage = IoVaultStorage(vault.path);
      write('list.md', list);
      write('trip.md', '- [[list#甲]]\n- [[list#甲|甲]]\n');
      write('待選行程/wish.md', '- [[list#甲]]\n');
      write('other.md', '- [[list#乙]]\n');
      write('.stversions/trip.md', '- [[list#甲]]\n');
    });

    Future<PlaceRenamePlan?> plan(
      String to, {
      String? content,
      int block = 0,
      Map<String, String> more = const {},
    }) {
      if (content != null) write('list.md', content);
      final found = findPlaceBlocks(read('list.md'), _schema)[block];
      return planPlaceRename(
        storage: storage,
        schema: _schema,
        path: 'list.md',
        ref: PlaceRef(section: found.section, raw: found.raw, occurrence: 0),
        changes: {_nameKey: to, ...more},
      );
    }

    test('預覽數量，不寫任何檔案', () async {
      final result = (await plan('丙'))!;
      expect((result.files, result.links), (3, 4));
      expect(read('trip.md'), contains('#甲'));
      expect(await storage.exists(backupRoot), isFalse);
    });

    test('套用：景點、清單自己、行程、待選一起改，隱藏檔不動，先備份', () async {
      final result = (await plan('丙', more: {'備註': '新的'}))!;
      final failed = await applyPlaceRename(
        storage: storage,
        schema: _schema,
        plan: result,
      );
      expect(failed, isEmpty);
      expect(
        read('list.md'),
        '## 🏨 住宿\n\n\n### 丙\n- 備註：新的\n\n### 乙\n- 備註：在 [[#丙]] 旁邊\n',
      );
      expect(read('trip.md'), '- [[list#丙]]\n- [[list#丙|丙]]\n');
      expect(read('待選行程/wish.md'), '- [[list#丙]]\n');
      expect(read('other.md'), '- [[list#乙]]\n');
      expect(read('.stversions/trip.md'), '- [[list#甲]]\n');
      final backups = Directory('${vault.path}/$backupRoot').listSync();
      final folder = backups.single.path;
      expect(File('$folder/list.md').readAsStringSync(), list);
      expect(File('$folder/trip.md').readAsStringSync(), contains('#甲'));
    });

    test('沒有連結、沒改名：回傳 null', () async {
      expect(await plan('甲'), isNull);
      write('trip.md', '');
      write('待選行程/wish.md', '');
      expect(await plan('丙', content: '## 🏨 住宿\n### 甲\n- 備註：\n'), isNull);
    });

    test('改的是同名的第二個：連結指到第一個，不動', () async {
      const content = '## 🏨 住宿\n### 甲\n- 備註：1\n\n### 甲\n- 備註：2\n';
      expect(await plan('丙', content: content, block: 1), isNull);
      expect(await plan('丙', content: content), isNotNull);
    });

    test('新名稱已經有別的景點：擋下', () async {
      await expectLater(plan('乙'), throwsA(isA<PlaceInsertException>()));
    });

    test('預覽後連結數變了：什麼都不改、不備份', () async {
      final result = (await plan('丙'))!;
      write('trip.md', '- [[list#甲]]\n');
      await expectLater(
        applyPlaceRename(storage: storage, schema: _schema, plan: result),
        throwsA(isA<PlaceRenameChangedException>()),
      );
      expect(read('list.md'), list);
      expect(await storage.exists(backupRoot), isFalse);
    });

    test('清單寫不進去：其他筆記都不動', () async {
      final result = (await plan('丙'))!;
      await expectLater(
        applyPlaceRename(
          storage: _FailOn(vault.path, 'list.md'),
          schema: _schema,
          plan: result,
        ),
        throwsA(isA<VaultStorageException>()),
      );
      expect(read('trip.md'), contains('#甲'));
    });

    test('某份筆記寫不進去：其他照改，回報那一份', () async {
      final result = (await plan('丙'))!;
      final failed = await applyPlaceRename(
        storage: _FailOn(vault.path, 'trip.md'),
        schema: _schema,
        plan: result,
      );
      expect(failed, {'trip.md'});
      expect(read('list.md'), contains('### 丙'));
      expect(read('待選行程/wish.md'), contains('#丙'));
    });
  });
}

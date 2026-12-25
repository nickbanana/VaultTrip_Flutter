import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/migration_backup.dart';
import 'package:vault_trip/services/storage/reschedule_files.dart';

late final VaultSchema _schema;

const _section = '📋 行程概要';

const _srcNote = '''
## 📋 行程概要

### 📆 2027/03/12（五）

- 10:00-11:00 甲
  - 說明
- 14:00 丁

### 📆 2027/03/13（六）

- 09:00 早
- 12:00 午

## ✅ 待辦事項

- [ ] 出門：甲 #出門 📅 2027-03-12 ⏰ 2027-03-12 09:30
''';

const _dstNote = '''
## 📋 行程概要

### 📆 2027/03/16（二）

- 09:00 早
- 12:00 午
''';

DayRef _refOf(String content, int dayIndex) {
  final note =
      SchemaParser(_schema).parse(filePath: 'trip.md', content: content)
          as ItineraryNote;
  final items = (note.data[_section] as List).cast<Map<String, dynamic>>();
  return locateDayAt(
    content: content,
    schema: _schema,
    section: _section,
    items: items,
    index: dayIndex,
  )!;
}

/// 記錄寫入次數，並在指定路徑寫入時拋出錯誤
class _SpyStorage extends IoVaultStorage {
  final Set<String> failWrite;
  final List<String> written = [];

  _SpyStorage(super.rootPath, {this.failWrite = const {}});

  @override
  Future<void> writeString(String path, String content) async {
    if (failWrite.contains(path)) {
      throw StateError('模擬寫入失敗：$path');
    }
    written.add(path);
    await super.writeString(path, content);
  }
}

void main() {
  setUpAll(() {
    _schema = SchemaLoader().parse(
      File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
    );
  });

  late Directory vault;
  late File srcFile;
  late File dstFile;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_reschedule_test');
    addTearDown(() => vault.delete(recursive: true));
    srcFile = File('${vault.path}/a.md')..writeAsStringSync(_srcNote);
    dstFile = File('${vault.path}/b.md')..writeAsStringSync(_dstNote);
  });

  UnitRef srcRef() =>
      UnitRef(day: _refOf(_srcNote, 0), index: 0, date: DateTime(2027, 3, 12));

  test('跨檔成功：兩檔內容正確，備份資料夾剛好一個且存著兩個原檔', () async {
    await moveUnitToDay(
      storage: IoVaultStorage(vault.path),
      schema: _schema,
      sourcePath: 'a.md',
      source: srcRef(),
      targetPath: 'b.md',
      target: _refOf(_dstNote, 0),
      targetDate: DateTime(2027, 3, 16),
      keepTime: true,
    );

    expect(srcFile.readAsStringSync(), isNot(contains('10:00-11:00 甲')));
    expect(srcFile.readAsStringSync(), isNot(contains('出門：甲')));
    expect(dstFile.readAsStringSync(), contains('- 10:00-11:00 甲\n  - 說明'));
    expect(
      dstFile.readAsStringSync(),
      contains('- [ ] 出門：甲 #出門 📅 2027-03-16 ⏰ 2027-03-16 09:30'),
    );

    final backups = Directory(
      '${vault.path}/$backupRoot',
    ).listSync().whereType<Directory>().toList();
    expect(backups, hasLength(1));
    expect(File('${backups.single.path}/a.md').readAsStringSync(), _srcNote);
    expect(File('${backups.single.path}/b.md').readAsStringSync(), _dstNote);
  });

  test('同檔：只寫一次、不建立備份資料夾', () async {
    final spy = _SpyStorage(vault.path);
    await moveUnitToDay(
      storage: spy,
      schema: _schema,
      sourcePath: 'a.md',
      source: srcRef(),
      targetPath: 'a.md',
      target: _refOf(_srcNote, 1),
      targetDate: DateTime(2027, 3, 13),
      keepTime: true,
    );

    expect(spy.written, ['a.md']);
    expect(Directory('${vault.path}/$backupRoot').existsSync(), isFalse);
    final updated = srcFile.readAsStringSync();
    expect(updated, contains('📅 2027-03-13 ⏰ 2027-03-13 09:30'));
    final days = findDayBlocks(updated, _schema);
    expect(dayBodyOf(days[0]).trim(), '- 14:00 丁');
    expect(
      dayBodyOf(days[1]).trim(),
      '- 09:00 早\n- 10:00-11:00 甲\n  - 說明\n- 12:00 午',
    );
  });

  test('來源那天在開面板後被改過：丟 DayNotFoundException，兩檔逐字不變，無備份', () async {
    final ref = srcRef();
    final targetRef = _refOf(_dstNote, 0);
    final modified = _srcNote.replaceFirst('- 14:00 丁', '- 14:00 同步進來');
    srcFile.writeAsStringSync(modified);

    await expectLater(
      moveUnitToDay(
        storage: IoVaultStorage(vault.path),
        schema: _schema,
        sourcePath: 'a.md',
        source: ref,
        targetPath: 'b.md',
        target: targetRef,
        targetDate: DateTime(2027, 3, 16),
        keepTime: true,
      ),
      throwsA(isA<DayNotFoundException>()),
    );

    expect(srcFile.readAsStringSync(), modified);
    expect(dstFile.readAsStringSync(), _dstNote);
    expect(Directory('${vault.path}/$backupRoot').existsSync(), isFalse);
  });

  test('目標那天在開面板後被改過：丟 DayNotFoundException，兩檔逐字不變，無備份', () async {
    final ref = srcRef();
    final targetRef = _refOf(_dstNote, 0);
    final modified = _dstNote.replaceFirst('- 12:00 午', '- 12:00 同步進來');
    dstFile.writeAsStringSync(modified);

    await expectLater(
      moveUnitToDay(
        storage: IoVaultStorage(vault.path),
        schema: _schema,
        sourcePath: 'a.md',
        source: ref,
        targetPath: 'b.md',
        target: targetRef,
        targetDate: DateTime(2027, 3, 16),
        keepTime: true,
      ),
      throwsA(isA<DayNotFoundException>()),
    );

    expect(srcFile.readAsStringSync(), _srcNote);
    expect(dstFile.readAsStringSync(), modified);
    expect(Directory('${vault.path}/$backupRoot').existsSync(), isFalse);
  });

  test('寫目標時失敗：來源逐字不變', () async {
    final spy = _SpyStorage(vault.path, failWrite: {'b.md'});
    await expectLater(
      moveUnitToDay(
        storage: spy,
        schema: _schema,
        sourcePath: 'a.md',
        source: srcRef(),
        targetPath: 'b.md',
        target: _refOf(_dstNote, 0),
        targetDate: DateTime(2027, 3, 16),
        keepTime: true,
      ),
      throwsA(isA<StateError>()),
    );

    expect(srcFile.readAsStringSync(), _srcNote);
    expect(dstFile.readAsStringSync(), _dstNote);
  });

  test('目標寫完、來源寫入失敗：丟 SourceNotRemovedException，兩邊都有項目', () async {
    final spy = _SpyStorage(vault.path, failWrite: {'a.md'});
    await expectLater(
      moveUnitToDay(
        storage: spy,
        schema: _schema,
        sourcePath: 'a.md',
        source: srcRef(),
        targetPath: 'b.md',
        target: _refOf(_dstNote, 0),
        targetDate: DateTime(2027, 3, 16),
        keepTime: true,
      ),
      throwsA(isA<SourceNotRemovedException>()),
    );

    expect(srcFile.readAsStringSync(), _srcNote);
    expect(dstFile.readAsStringSync(), contains('- 10:00-11:00 甲\n  - 說明'));
  });

  group('returnUnitToWishlist', () {
    test('同名檔案存在 → 建立 <名稱>2.md，原檔逐字不變，出門提醒刪除', () async {
      final existing = File('${vault.path}/待選行程/甲.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('原本的檔案');

      final created = await returnUnitToWishlist(
        storage: IoVaultStorage(vault.path),
        schema: _schema,
        sourcePath: 'a.md',
        source: srcRef(),
        existingPath: null,
        details: const [],
        folder: '待選行程',
        stem: '甲',
        newContent: '## 路線\n\n- **甲**\n',
      );

      expect(created, '待選行程/甲2.md');
      expect(existing.readAsStringSync(), '原本的檔案');
      expect(
        File('${vault.path}/待選行程/甲2.md').readAsStringSync(),
        '## 路線\n\n- **甲**\n',
      );
      expect(srcFile.readAsStringSync(), isNot(contains('10:00-11:00 甲')));
      expect(srcFile.readAsStringSync(), isNot(contains('出門：甲')));
    });

    test('既有檔案沒有要補的 → 只改來源、不寫既有檔、有備份', () async {
      final existing = File('${vault.path}/待選行程/甲.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('原本的檔案\n');
      final spy = _SpyStorage(vault.path);

      final returned = await returnUnitToWishlist(
        storage: spy,
        schema: _schema,
        sourcePath: 'a.md',
        source: srcRef(),
        existingPath: '待選行程/甲.md',
        details: const [],
        folder: '待選行程',
        stem: '甲',
        newContent: '',
      );

      expect(returned, '待選行程/甲.md');
      expect(spy.written, ['a.md']);
      expect(existing.readAsStringSync(), '原本的檔案\n');
      expect(Directory('${vault.path}/$backupRoot').listSync(), hasLength(1));
    });

    for (final details in [
      const <String>[],
      const ['  - 說明'],
    ]) {
      test('既有檔案已經不在（補 ${details.length} 行）→ 來源不變、沒有備份', () async {
        await expectLater(
          returnUnitToWishlist(
            storage: IoVaultStorage(vault.path),
            schema: _schema,
            sourcePath: 'a.md',
            source: srcRef(),
            existingPath: '待選行程/甲.md',
            details: details,
            folder: '待選行程',
            stem: '甲',
            newContent: '',
          ),
          throwsA(isA<WishlistFileMissingException>()),
        );
        expect(srcFile.readAsStringSync(), _srcNote);
        expect(Directory('${vault.path}/$backupRoot').existsSync(), isFalse);
      });
    }

    test('既有檔案寫入失敗 → 來源不變', () async {
      File('${vault.path}/待選行程/甲.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('## 路線\n- 甲\n');
      final spy = _SpyStorage(vault.path, failWrite: {'待選行程/甲.md'});

      await expectLater(
        returnUnitToWishlist(
          storage: spy,
          schema: _schema,
          sourcePath: 'a.md',
          source: srcRef(),
          existingPath: '待選行程/甲.md',
          details: const ['  - 說明'],
          folder: '待選行程',
          stem: '甲',
          newContent: '',
        ),
        throwsA(isA<StateError>()),
      );

      expect(srcFile.readAsStringSync(), _srcNote);
    });

    test('來源刪除失敗 → SourceNotRemovedException，兩邊都有', () async {
      final spy = _SpyStorage(vault.path, failWrite: {'a.md'});

      await expectLater(
        returnUnitToWishlist(
          storage: spy,
          schema: _schema,
          sourcePath: 'a.md',
          source: srcRef(),
          existingPath: null,
          details: const [],
          folder: '待選行程',
          stem: '甲',
          newContent: '## 路線\n\n- **甲**\n',
        ),
        throwsA(isA<SourceNotRemovedException>()),
      );

      expect(srcFile.readAsStringSync(), _srcNote);
      expect(
        File('${vault.path}/待選行程/甲.md').readAsStringSync(),
        '## 路線\n\n- **甲**\n',
      );
    });
  });
}

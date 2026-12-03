import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

/// 讀完之後模擬同步工具改寫檔案
class _ChangedAfterRead extends IoVaultStorage {
  const _ChangedAfterRead(super.rootPath);

  @override
  Future<String> readString(String path) async {
    final content = await super.readString(path);
    File('$rootPath/$path').writeAsStringSync('同步進來的新內容');
    return content;
  }
}

/// 任何寫入都失敗
class _NoWrite extends IoVaultStorage {
  const _NoWrite(super.rootPath);

  @override
  Future<void> writeString(String path, String content) async =>
      throw StateError('不應該寫入');
}

void main() {
  const original = '## 🏨 住宿\n';
  late Directory vault;
  late File file;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_editor_test');
    addTearDown(() => vault.delete(recursive: true));
    file = File('${vault.path}/list.md')..writeAsStringSync(original);
  });

  Future<void> add(
    VaultStorage storage, {
    String path = 'list.md',
    String section = '🏨 住宿',
  }) => addPlace(
    storage: storage,
    path: path,
    schema: _schema,
    sectionHeading: section,
    values: const {'景點名稱': '乙'},
  );

  test('寫入最新內容', () async {
    file.writeAsStringSync('# 改過\n## 🏨 住宿\n');
    await add(IoVaultStorage(vault.path));
    expect(
      file.readAsStringSync(),
      insertPlaceItem(
        content: '# 改過\n## 🏨 住宿\n',
        schema: _schema,
        sectionHeading: '🏨 住宿',
        values: const {'景點名稱': '乙'},
      ),
    );
  });

  test('讀寫之間被改：丟 VaultEditConflict，保留對方內容', () async {
    await expectLater(
      add(_ChangedAfterRead(vault.path)),
      throwsA(isA<VaultEditConflict>()),
    );
    expect(file.readAsStringSync(), '同步進來的新內容');
  });

  test('檔案不存在：notFound，不建立檔案', () async {
    await expectLater(
      add(IoVaultStorage(vault.path), path: '沒有.md'),
      throwsA(
        isA<VaultStorageException>().having(
          (e) => e.isNotFound,
          'isNotFound',
          isTrue,
        ),
      ),
    );
    expect(File('${vault.path}/沒有.md').existsSync(), isFalse);
  });

  const withPlace = '## 🏨 住宿\n### 甲\n- 地址：\n';
  const ref = PlaceRef(
    section: '🏨 住宿',
    raw: '### 甲\n- 地址：',
    occurrence: 0,
  );
  Future<void> edit(VaultStorage storage, Map<String, String> changes) =>
      editPlace(
        storage: storage,
        path: 'list.md',
        schema: _schema,
        ref: ref,
        changes: changes,
      );
  Future<void> remove(VaultStorage storage) => removePlace(
    storage: storage,
    path: 'list.md',
    schema: _schema,
    ref: ref,
  );

  test('editPlace 寫入修改', () async {
    file.writeAsStringSync(withPlace);
    await edit(IoVaultStorage(vault.path), {'地址': 'a'});
    expect(file.readAsStringSync(), '## 🏨 住宿\n### 甲\n- 地址：a\n');
  });

  test('removePlace 刪除景點', () async {
    file.writeAsStringSync(withPlace);
    await remove(IoVaultStorage(vault.path));
    expect(file.readAsStringSync(), '## 🏨 住宿\n');
  });

  for (final (name, run) in [
    ('editPlace', (VaultStorage s) => edit(s, {'地址': 'a'})),
    ('removePlace', remove),
  ]) {
    test('$name 讀寫之間被改：丟 VaultEditConflict，保留對方內容', () async {
      file.writeAsStringSync(withPlace);
      await expectLater(
        run(_ChangedAfterRead(vault.path)),
        throwsA(isA<VaultEditConflict>()),
      );
      expect(file.readAsStringSync(), '同步進來的新內容');
    });
  }

  test('沒有變更就不寫檔', () async {
    file.writeAsStringSync(withPlace);
    await edit(_NoWrite(vault.path), const {});
  });

  test('區塊不存在：丟 PlaceInsertException，檔案不變', () async {
    await expectLater(
      add(IoVaultStorage(vault.path), section: '🍜 美食推薦'),
      throwsA(isA<PlaceInsertException>()),
    );
    expect(file.readAsStringSync(), original);
  });
}

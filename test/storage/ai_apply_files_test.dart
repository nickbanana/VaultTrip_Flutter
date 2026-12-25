import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_apply.dart';
import 'package:vault_trip/services/storage/ai_apply_files.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 放在記憶體的儲存，記錄讀寫順序，可以指定哪個路徑寫入失敗
class _MemoryStorage extends NoVaultStorage {
  final Map<String, String> files;
  final log = <String>[];
  bool Function(String path)? failWrite;

  /// 每次讀檔之後呼叫（模擬同步工具在中途改檔案）
  void Function(String path)? afterRead;
  _MemoryStorage(this.files);

  int _stamp = 0;
  final _modified = <String, int>{};

  void touch(String path, String content) {
    files[path] = content;
    _modified[path] = ++_stamp;
  }

  @override
  Future<bool> exists(String path) async => files.containsKey(path);

  @override
  Future<String> readString(String path) async {
    log.add('read $path');
    final content = files[path];
    if (content == null) {
      throw VaultStorageException(
        path,
        '找不到',
        kind: VaultStorageErrorKind.notFound,
      );
    }
    afterRead?.call(path);
    return content;
  }

  void _write(String path, String content) {
    if (failWrite?.call(path) ?? false) {
      throw VaultStorageException(path, '寫不進去');
    }
    log.add('write $path');
    touch(path, content);
  }

  @override
  Future<bool> createIfMissing(String path, String content) async {
    if (files.containsKey(path)) return false;
    _write(path, content);
    return true;
  }

  @override
  Future<void> writeString(String path, String content) async =>
      _write(path, content);

  @override
  Future<VaultFileStat?> stat(String path) async => files.containsKey(path)
      ? VaultFileStat(
          modified: DateTime.fromMillisecondsSinceEpoch(_modified[path] ?? 0),
          size: files[path]!.length,
        )
      : null;
}

void main() {
  final now = DateTime(2026, 12, 26, 15, 30);
  const backup = '.vault_trip/backups/20261226-153000';
  late _MemoryStorage storage;

  setUp(() {
    storage = _MemoryStorage({'a.md': '甲\n乙\n', 'b.md': '丙\n', 'c.md': '丁\n'});
  });

  Map<String, String> before([List<String> paths = const ['a.md', 'b.md']]) => {
    for (final p in paths) p: storage.files[p]!,
  };

  List<String> writes() => [
    for (final l in storage.log)
      if (l.startsWith('write ')) l.substring(6),
  ];

  test('先重讀全部、備份舊內容，再寫：新檔案、有新增的、只有刪除的', () async {
    final old = before();
    await writeAiFiles(
      storage: storage,
      before: old,
      files: (
        updated: {'a.md': '甲\n', 'b.md': '丙\n戊\n'},
        created: {'new.md': '新\n'},
      ),
      now: now,
    );
    expect(writes(), [
      '$backup/a.md',
      '$backup/b.md',
      'new.md',
      'b.md',
      'a.md',
    ]);
    expect(storage.files['$backup/a.md'], '甲\n乙\n');
    expect(storage.files['a.md'], '甲\n');
    expect(storage.files['b.md'], '丙\n戊\n');
    expect(storage.files['new.md'], '新\n');
    expect(storage.files['c.md'], '丁\n');
    final firstWrite = storage.log.indexWhere((l) => l.startsWith('write'));
    expect(
      storage.log.take(firstWrite),
      containsAll(['read a.md', 'read b.md']),
    );
  });

  test('搬移：只多不少的檔案先寫，有刪除的後寫', () async {
    await writeAiFiles(
      storage: storage,
      before: before(),
      files: (updated: {'a.md': '甲\n改\n', 'b.md': '丙\n乙\n'}, created: const {}),
      now: now,
    );
    expect(writes().where((p) => !p.startsWith('.')), ['b.md', 'a.md']);
  });

  test('只有新檔案：不必備份', () async {
    await writeAiFiles(
      storage: storage,
      before: const {},
      files: (updated: const {}, created: {'new.md': '新\n'}),
      now: now,
    );
    expect(writes(), ['new.md']);
  });

  for (final (name, change) in <(String, void Function(_MemoryStorage))>[
    ('被改過', (s) => s.touch('b.md', '別人改的\n')),
    ('不見了', (s) => s.files.remove('b.md')),
    ('新檔案的路徑被占用', (s) => s.touch('new.md', '別人的\n')),
  ]) {
    test('$name：什麼都不寫', () async {
      final old = before();
      change(storage);
      final snapshot = {...storage.files};
      await expectLater(
        writeAiFiles(
          storage: storage,
          before: old,
          files: (
            updated: {'a.md': '改\n', 'b.md': '改\n'},
            created: {'new.md': '新\n'},
          ),
          now: now,
        ),
        throwsA(isA<AiApplyOutdated>()),
      );
      expect(writes(), isEmpty);
      expect(storage.files, snapshot);
    });
  }

  test('備份失敗：什麼都不寫', () async {
    storage.failWrite = (p) => p.startsWith('.vault_trip');
    await expectLater(
      writeAiFiles(
        storage: storage,
        before: before(),
        files: (updated: {'a.md': '改\n'}, created: {'new.md': '新\n'}),
        now: now,
      ),
      throwsA(isA<VaultStorageException>()),
    );
    expect(storage.files['a.md'], '甲\n乙\n');
    expect(storage.files.containsKey('new.md'), isFalse);
  });

  test('寫到一半失敗：說明寫了哪些、還剩哪些、備份在哪', () async {
    storage.failWrite = (p) => p == 'b.md';
    final old = before(['a.md', 'b.md', 'c.md']);
    try {
      await writeAiFiles(
        storage: storage,
        before: old,
        files: (
          updated: {'a.md': '甲\n乙\n改\n', 'b.md': '改\n', 'c.md': '改\n'},
          created: const {},
        ),
        now: now,
      );
      fail('要丟例外');
    } on AiApplyInterrupted catch (e) {
      expect(e.written, ['a.md']);
      expect(e.remaining, ['b.md', 'c.md']);
      expect(e.backupFolder, backup);
      expect(e.cause, isA<VaultStorageException>());
    }
    expect(storage.files['a.md'], '甲\n乙\n改\n');
    expect(storage.files['b.md'], '丙\n');
    expect(storage.files['c.md'], '丁\n');
  });

  test('重讀之後、寫入之前被改：不覆蓋', () async {
    final old = before();
    var reads = 0;
    storage.afterRead = (path) {
      // 第三次讀 b.md 是寫入前那次（檢查、備份、寫入）
      if (path == 'b.md' && ++reads == 2) storage.touch('b.md', '別人改的\n');
    };
    try {
      await writeAiFiles(
        storage: storage,
        before: old,
        files: (
          updated: {'a.md': '甲\n乙\n改\n', 'b.md': '改\n'},
          created: const {},
        ),
        now: now,
      );
      fail('要丟例外');
    } on AiApplyInterrupted catch (e) {
      expect(e.cause, isA<VaultEditConflict>());
      expect(e.remaining, ['b.md']);
    }
    expect(storage.files['b.md'], '別人改的\n');
  });

  test('新檔案建立時才被占用：不覆蓋', () async {
    storage.failWrite = null;
    final AiFiles files = (updated: const {}, created: {'new.md': '新\n'});
    final racing = _RacingStorage({...storage.files});
    try {
      await writeAiFiles(
        storage: racing,
        before: const {},
        files: files,
        now: now,
      );
      fail('要丟例外');
    } on AiApplyInterrupted catch (e) {
      expect(e.remaining, ['new.md']);
    }
    expect(racing.files['new.md'], '別人的\n');
  });
}

/// 檢查時還沒有檔案，建立時已經被別人建好
class _RacingStorage extends _MemoryStorage {
  _RacingStorage(super.files);

  @override
  Future<bool> createIfMissing(String path, String content) async {
    touch(path, '別人的\n');
    return false;
  }
}

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/services/share/note_sharer.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';

class FakeSharer implements NoteSharer {
  final calls = <String>[];

  @override
  Future<void> shareText(String markdown, {required String title}) async =>
      calls.add('text|$title|$markdown');

  @override
  Future<void> shareFile(String markdown, {required String fileName}) async =>
      calls.add('file|$fileName|$markdown');

  @override
  Future<void> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) async => calls.add('bytes|$fileName|$mimeType');
}

const _md = '# 標題\n\n- [ ] 待辦 ⏰ 2027-01-25 10:00 JST\n- **粗體** [[景點]]\n';

Future<FakeSharer> _open(WidgetTester tester) async {
  final sharer = FakeSharer();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        noteSharerProvider.overrideWithValue(sharer),
        noteContentProvider.overrideWith((ref, path) async => _md),
      ],
      child: MaterialApp(
        builder: legacyMaterialBridge,
        home: const NoteViewerScreen(filePath: '/vault/行程/D09.md'),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
  return sharer;
}

void main() {
  test('分享內容的換行統一成 \\n，其餘原文不動', () {
    expect(markdownForShare('# 甲\r\n\r\n- 乙\r\n'), '# 甲\n\n- 乙\n');
    expect(markdownForShare(_md), _md);
  });

  testWidgets('分享 Markdown 文字：送出原文與不含副檔名的標題', (tester) async {
    final sharer = await _open(tester);
    await tester.tap(find.byKey(const Key('note-share')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享 Markdown 文字'));
    await tester.pumpAndSettle();
    expect(sharer.calls, ['text|D09|$_md']);
  });

  testWidgets('分享 .md 檔：檔名保留副檔名', (tester) async {
    final sharer = await _open(tester);
    await tester.tap(find.byKey(const Key('note-share')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('分享 .md 檔'));
    await tester.pumpAndSettle();
    expect(sharer.calls, ['file|D09.md|$_md']);
  });
}

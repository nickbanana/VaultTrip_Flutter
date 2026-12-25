import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/onboarding/trip_onboarding.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 選旅途資料夾，並依資料夾的狀況引導：
/// - 空資料夾：詢問是否建立 schema.yml 與範例筆記
/// - 已有內容但沒有 schema.yml：顯示辨識結果，詢問是否建立 schema.yml
/// - 已有 schema.yml：只顯示辨識結果
///
/// 使用者取消選擇時什麼都不做。所有寫入都是「不覆蓋」。
Future<void> pickFolderWithOnboarding(
  BuildContext context,
  WidgetRef ref,
) async {
  final picked = await ref
      .read(settingsProvider.notifier)
      .selectAndSaveVaultPath();
  if (!picked || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  final storage = await ref.read(vaultStorageProvider.future);
  final kind = await inspectFolder(storage);
  if (!context.mounted) return;

  switch (kind) {
    case FolderKind.empty:
      final create = await _confirm(
        context,
        title: '這是空的資料夾',
        message:
            '要建立 schema.yml 和兩份範例筆記（行程、景點）嗎？\n'
            '之後可以直接在這個資料夾裡用 Obsidian 或其他編輯器修改。',
        confirmLabel: '建立',
      );
      if (create != true) return;
      final schemaSource = await ref.read(builtInSchemaSourceProvider.future);
      final List<String> created;
      try {
        created = await createTripScaffold(
          storage,
          schemaSource: schemaSource,
          now: DateTime.now(),
        );
      } on VaultStorageException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('無法建立檔案：$e')));
        return;
      }
      await _reload(ref);
      messenger.showSnackBar(
        SnackBar(content: Text('已建立 ${created.length} 個檔案')),
      );
    case FolderKind.noSchema:
      final summary = await _recognizedSummary(ref);
      if (!context.mounted) return;
      final create = await _confirm(
        context,
        title: '沒有找到 schema.yml',
        message:
            '$summary\n'
            '目前使用內建 schema。要在資料夾建立一份 schema.yml 方便日後調整嗎？（不會覆蓋任何檔案）',
        confirmLabel: '建立 schema.yml',
      );
      if (create != true) return;
      final bool created;
      try {
        created = await ref.read(schemaActionsProvider).createFolderSchema();
      } on VaultStorageException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('無法建立檔案：$e')));
        return;
      }
      await _reload(ref);
      messenger.showSnackBar(
        SnackBar(
          content: Text(created ? '已建立 schema.yml' : '資料夾內已有 schema.yml，未覆蓋'),
        ),
      );
    case FolderKind.hasSchema:
      await _reload(ref);
      // 重新載入期間畫面可能已被換掉，這時不能再用 ref（e2e 測試遇過）
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(await _recognizedSummary(ref))),
      );
  }
}

Future<void> _reload(WidgetRef ref) =>
    ref.read(parsedNotesProvider.notifier).updateNotes();

/// 例如「辨識到：行程 11 份、景點清單 5 份、其他 8 份。」
Future<String> _recognizedSummary(WidgetRef ref) async {
  final notes = (await ref.read(parsedNotesProvider.future)).notes;
  final itineraries = notes.whereType<ItineraryNote>().length;
  final places = notes.whereType<LocationNote>().length;
  final others = notes.length - itineraries - places;
  return '辨識到：行程 $itineraries 份、景點清單 $places 份、其他 $others 份。';
}

Future<bool?> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) => showDialog<bool>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: Text(message),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('先不要'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(confirmLabel),
      ),
    ],
  ),
);

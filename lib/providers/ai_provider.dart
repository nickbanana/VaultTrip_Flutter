import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 組出給 AI 的內容要用的資料：等筆記、schema、連結索引都載入後，讀行程與景點清單的原文。
/// 畫面關掉就丟掉，下次開啟重讀，拿到的一定是最新的檔案。
final aiVaultDataProvider = FutureProvider.autoDispose<AiVaultData>((
  ref,
) async {
  final parsed = await ref.watch(parsedNotesProvider.future);
  final schema = (await ref.watch(schemaStatusProvider.future)).schema;
  final index = await ref.watch(wikiLinkIndexProvider.future);
  final configured = await ref.watch(wishlistFolderProvider.future);
  final directories = await ref.watch(vaultDirectoriesProvider.future);
  final storage = await ref.watch(vaultStorageProvider.future);

  final contents = <String, String>{};
  await Future.wait([
    for (final note in parsed.notes)
      if (note is! GenericNote)
        () async {
          // 剛好被刪掉的檔案就當作沒有
          final text = await storage.readStringIfExists(note.filePath);
          if (text != null) contents[note.filePath] = text;
        }(),
  ]);
  return AiVaultData(
    notes: parsed.notes,
    contents: contents,
    schema: schema,
    index: index,
    wishlistFolder: effectiveWishlistFolder(configured, directories),
  );
}, retry: (_, _) => null);

const String _guideCopiedKey = 'ai_guide_copied';

/// 上次複製給 AI 的完整規則的版本碼；沒複製過為 null。
/// 和現在的規則不同，就提醒要重新複製。
class AiGuideCopiedNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async =>
      SharedPreferencesAsync().getString(_guideCopiedKey);

  Future<void> markCopied(String guide) async {
    final version = aiVersion(guide);
    await SharedPreferencesAsync().setString(_guideCopiedKey, version);
    state = AsyncData(version);
  }
}

final aiGuideCopiedProvider =
    AsyncNotifierProvider<AiGuideCopiedNotifier, String?>(
      AiGuideCopiedNotifier.new,
    );

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/ai/ai_agent.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';

/// 組出給 AI 的內容要用的資料：等筆記、schema、連結索引都載入後，讀每份筆記的原文。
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
    wishlistFolder: effectiveWishlistFolder(
      configured,
      directories,
      fromSchema: schema.folders.wishlist,
    ),
  );
}, retry: (_, _) => null);

const String _agentKey = 'ai_agent';

/// 常用的 AI；沒選過是 Claude
class AiAgentNotifier extends AsyncNotifier<AiAgent> {
  @override
  Future<AiAgent> build() async =>
      AiAgent.fromStorage(await SharedPreferencesAsync().getString(_agentKey));

  Future<void> select(AiAgent agent) async {
    state = AsyncData(agent);
    await SharedPreferencesAsync().setString(_agentKey, agent.storageValue);
  }
}

final aiAgentProvider = AsyncNotifierProvider<AiAgentNotifier, AiAgent>(
  AiAgentNotifier.new,
);

/// 舊版只記一份（Claude）；其他 AI 另用各自的鍵
String _guideCopiedKey(AiAgent agent) => agent == AiAgent.claude
    ? 'ai_guide_copied'
    : 'ai_guide_copied_${agent.storageValue}';

/// 各個 AI 上次複製的完整規則版本碼；沒複製過的沒有。
/// 和現在的規則不同，就提醒要重新複製。每個 AI 各記各的，同時用好幾個時才不會誤報。
class AiGuideCopiedNotifier extends AsyncNotifier<Map<AiAgent, String>> {
  @override
  Future<Map<AiAgent, String>> build() async {
    final prefs = SharedPreferencesAsync();
    return {
      for (final agent in AiAgent.values)
        agent: ?await prefs.getString(_guideCopiedKey(agent)),
    };
  }

  Future<void> markCopied(
    String guide, {
    AiAgent agent = AiAgent.claude,
  }) async {
    // 先等 build 讀完，不然讀到的舊值會蓋掉剛存的
    final current = await future;
    final version = aiVersion(guide);
    await SharedPreferencesAsync().setString(_guideCopiedKey(agent), version);
    state = AsyncData({...current, agent: version});
  }
}

final aiGuideCopiedProvider =
    AsyncNotifierProvider<AiGuideCopiedNotifier, Map<AiAgent, String>>(
      AiGuideCopiedNotifier.new,
    );

const String _removedKey = 'ai_removed_segments';

/// 最多記住幾段移除過的
const int _maxRemoved = 200;

/// 移除過的記多久。過期就忘記：之後 AI 剛好給出一樣的內容，不該直接被藏起來
const Duration _removedFor = Duration(days: 7);

/// 現在時間；測試用固定的時間取代
final aiClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// 使用者從「套用 AI 的修改」移除的段落。剪貼簿裡的回覆還在，重新進來要維持移除。
/// 只記雜湊（見 `aiSegmentKeys`）與移除的時間，不存內容。
class AiRemovedNotifier extends AsyncNotifier<Set<String>> {
  /// 代號 → 移除的時間（毫秒），依移除的先後排列
  final _removedAt = <String, int>{};

  @override
  Future<Set<String>> build() async {
    final saved = await SharedPreferencesAsync().getStringList(_removedKey);
    final now = ref.read(aiClockProvider)().millisecondsSinceEpoch;
    _removedAt.clear();
    for (final entry in saved ?? const <String>[]) {
      final at = entry.lastIndexOf('|');
      final time = at == -1 ? null : int.tryParse(entry.substring(at + 1));
      if (time == null) continue;
      final age = now - time;
      // 手機時間往回調過的（負的）也當作過期
      if (age >= 0 && age <= _removedFor.inMilliseconds) {
        _removedAt[entry.substring(0, at)] = time;
      }
    }
    return {..._removedAt.keys};
  }

  Future<void> _save() async {
    state = AsyncData({..._removedAt.keys});
    await SharedPreferencesAsync().setStringList(_removedKey, [
      for (final MapEntry(:key, :value) in _removedAt.entries) '$key|$value',
    ]);
  }

  Future<void> remove(String key) async {
    await future;
    _removedAt
      ..remove(key)
      ..[key] = ref.read(aiClockProvider)().millisecondsSinceEpoch;
    while (_removedAt.length > _maxRemoved) {
      _removedAt.remove(_removedAt.keys.first);
    }
    await _save();
  }

  Future<void> restore(Iterable<String> keys) async {
    await future;
    keys.forEach(_removedAt.remove);
    await _save();
  }
}

final aiRemovedProvider = AsyncNotifierProvider<AiRemovedNotifier, Set<String>>(
  AiRemovedNotifier.new,
);

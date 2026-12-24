import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';

const String _wishlistFolderKey = 'wishlist_folder';

/// 使用者選的待選行程資料夾（相對於旅途資料夾）；沒選過是 null（會自動找名稱符合的資料夾）。
/// 換了旅途資料夾，路徑可能對不上，那時畫面會顯示「資料夾不存在」讓使用者重選。
class WishlistFolderNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async =>
      SharedPreferencesAsync().getString(_wishlistFolderKey);

  /// 設定資料夾；null 回到自動尋找
  Future<void> set(String? folder) async {
    final prefs = SharedPreferencesAsync();
    if (folder == null || folder.isEmpty) {
      await prefs.remove(_wishlistFolderKey);
    } else {
      await prefs.setString(_wishlistFolderKey, folder);
    }
    state = AsyncData(folder == null || folder.isEmpty ? null : folder);
  }
}

final wishlistFolderProvider =
    AsyncNotifierProvider<WishlistFolderNotifier, String?>(
      WishlistFolderNotifier.new,
    );

/// 旅途裡所有有檔案的資料夾（含上層），已排序
final vaultDirectoriesProvider = FutureProvider<List<String>>((ref) async {
  final files = await ref.watch(allVaultFilesProvider.future);
  final dirs = <String>{};
  for (final path in files) {
    final parts = path.split('/');
    for (var i = 1; i < parts.length; i++) {
      dirs.add(parts.sublist(0, i).join('/'));
    }
  }
  return dirs.toList()..sort();
});

/// 實際使用的待選資料夾（設定的、或自動找到的）；沒有為 null
final effectiveWishlistFolderProvider = Provider<String?>((ref) {
  final configured = ref.watch(wishlistFolderProvider).value;
  final dirs = ref.watch(vaultDirectoriesProvider).value ?? const [];
  return effectiveWishlistFolder(configured, dirs);
});

/// 待選資料夾裡的待選行程；還沒有資料夾或資料沒載入完是空的
final wishlistProvider = Provider<List<WishlistTrip>>((ref) {
  final folder = ref.watch(effectiveWishlistFolderProvider);
  final schema = ref.watch(activeSchemaProvider);
  final notes = ref.watch(parsedNotesProvider).value?.notes;
  final index = ref.watch(wikiLinkIndexProvider).value;
  if (folder == null || schema == null || notes == null || index == null) {
    return const [];
  }
  return collectWishlist(
    notes: notes,
    schema: schema,
    index: index,
    folder: folder,
  );
});

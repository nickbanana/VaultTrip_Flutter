# 代購參考圖片 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 代購品項可以加參考圖片（相簿或拍照），存進旅途資料夾，離線在清單、單日頁、景點頁看得到；一般筆記的 `![[圖片]]` 也能顯示。

**Architecture:** 代購項目多一個 `圖片：` 欄位，寫回沿用 `網址` 的逐行比對。圖片由 `services/images/` 處理成沒有 EXIF 的 JPEG，經 `VaultStorage` 新增的位元組讀寫存進 `附件/代購/`。所有顯示的地方共用一個元件與一個全螢幕頁。

**Tech Stack:** Flutter、Riverpod、`material_ui`。新增直接相依：`image_picker`、`image`（已是 `pdf` 的間接相依）。不改 Android 原生程式。

**Spec:** `docs/superpowers/specs/2027-01-02-shopping-images-design.md`

## Global Constraints

- schema 不變；沒有變動的筆記行一個字都不變。
- 圖片存在 `附件/代購/`，檔名 `品名-yyyyMMdd-HHmmss.jpg`，同名加 `-2`、`-3`…，絕不覆蓋，也絕不刪除圖片檔。
- 輸出：長邊最多 1600px（較小的不放大）、JPEG 品質 85、方向轉正、沒有 EXIF、透明背景補白色。
- 圖片副檔名（不分大小寫）：`jpg`、`jpeg`、`png`、`webp`、`gif`、`bmp`、`heic`。
- 先寫圖片、再寫筆記；圖片寫失敗就不改筆記；取消時什麼都不寫。
- 不要求相簿或相機權限，`AndroidManifest.xml` 不加 `CAMERA`。
- 介面文字加進 `app_zh.arb` 與 `app_en.arb` 後跑 `flutter gen-l10n`；`lib/views`、`lib/widgets` 不寫死中文（`test/i18n_coverage_test.dart` 會檢查）。
- 畫面 import `package:material_ui/material_ui.dart`；widget 測試沿用 `test/shopping_screen_test.dart` 的寫法（`syncVaultOverride`、`legacyMaterialBridge`、`testLocalizationsDelegates`）。假時鐘裡圖片不會真的解碼，測試找元件與 key，不比對像素。
- 每個 task 結束時 `dart format lib test`、`flutter analyze` 無問題、列出的測試通過。commit 訊息用中文，不 push。
- 從 `master` 開分支 `feat/shopping-images`，第一個 commit 只放這份計畫與設計文件。`docs/superpowers/specs/2027-01-02-day-map-hotel-design.md` 是別的工作，不要一起 commit。

## Review Focus

1. 360 寬的手機，一筆有圖又有收款、景點、連結三顆按鈕：品名仍讀得到，不溢出。（Task 5）
2. 一次選多張，其中一張讀不出來：其他張照樣加入，並提示。（Task 6）
3. 圖片還在處理就關掉編輯面板：不出錯，也沒有寫檔。（Task 6）
4. 資料夾裡有從電腦放進來的超大圖（超過 30 MB）：顯示破圖圖示，不載入、不閃退。（Task 4）
5. 全景照或極細長的圖：縮圖後兩邊都至少 1px。（Task 3）

## 檔案

| 檔案 | 責任 |
| --- | --- |
| `lib/services/storage/*.dart`（改） | 位元組讀取與「不存在才建立」 |
| `lib/services/schema/shopping_list.dart`（改） | `圖片：` 的解析與寫回 |
| `lib/services/images/image_links.dart`（新） | 哪些連結算圖片 |
| `lib/services/images/image_processing.dart`（新） | 任意圖片 → 乾淨的 JPEG |
| `lib/services/images/image_files.dart`（新） | 取檔名、寫進資料夾 |
| `lib/providers/vault_image_provider.dart`（新） | 路徑 → 位元組，含快取與大小上限 |
| `lib/providers/image_picking_provider.dart`（新） | 選圖、拍照、處理；測試用假的取代 |
| `lib/widgets/common/app_image.dart`（新） | 圖片來源、顯示元件、縮圖 |
| `lib/views/common/image_viewer_screen.dart`（新） | 全螢幕檢視 |
| `shopping_list_screen.dart`、`shopping_line.dart`、兩個代購卡片（改） | 縮圖 |
| `shopping_edit_sheet.dart`、`shopping_actions.dart`（改） | 加圖、移除、存檔順序 |
| `wikilink_preprocessor.dart`、`safe_content.dart`、`vault_markdown.dart`（改） | 一般筆記的圖片 |

---

### Task 1: 檔案層讀寫位元組

**Files:** Modify `lib/services/storage/vault_storage.dart`、`io_vault_storage.dart`、`saf_vault_storage.dart`、`guarded_saf_storage.dart`、`test/support/sync_vault.dart`；Test `test/storage/io_vault_storage_test.dart`、`saf_vault_storage_test.dart`、`guarded_saf_storage_test.dart`

**Interfaces — Produces**（加在 `VaultStorage`，`NoVaultStorage` 比照 `readString`、`createIfMissing` 丟 notFound）：

```dart
/// 讀取原始位元組。檔案不存在時丟出 [VaultStorageException]（`isNotFound`）。
Future<Uint8List> readBytes(String path);

/// 同 [createIfMissing]，內容是位元組。已存在回傳 false，絕不覆蓋。
Future<bool> createBytesIfMissing(String path, Uint8List bytes);
```

- [ ] **Step 1: 寫失敗的測試。** 位元組用 `Uint8List.fromList([0xFF, 0xD8, 0x00, 0x80])`（不是有效的 UTF-8）。
  - Io「位元組：建立缺少的資料夾、讀回相同內容」：`createBytesIfMissing('附件/代購/a.jpg', bytes)` 為 true，`readBytes` 等於 `bytes`。
  - Io「位元組：已存在不覆蓋」：第二次用別的內容呼叫為 false，讀回仍是第一次的內容。
  - Io「位元組：不存在丟 notFound」：`throwsA(isA<VaultStorageException>().having((e) => e.isNotFound, 'isNotFound', true))`。
  - Saf「建立位元組」：送出的 call 是 `write`，參數 `bytes` 等於輸入、`createOnly` 為 true。
  - Guarded「讀寫位元組前先處理沒存完的檔案」：留一份未完成的副本，只呼叫 `readBytes('a.jpg')`，原本沒寫完的筆記已補完（比照該檔現有的 `readString` 測試）。
- [ ] **Step 2: 確認失敗。** `flutter test test/storage`，預期編譯失敗（沒有 `createBytesIfMissing`）。
- [ ] **Step 3: 實作。** Io 的 `createIfMissing` 改成編碼後呼叫 `createBytesIfMissing`，失敗清掉空檔的處理只留一份；Saf 同樣共用，`readBytes` 已存在，補 `@override`；Guarded 先 `_settle()` 再轉給 `_inner`，不寫 journal（新檔案失敗時原生端會刪掉）。`SyncVaultStorage` 用同步 API 覆寫這兩個方法。
- [ ] **Step 4: 確認通過。** `flutter test test/storage`，全部通過。
- [ ] **Step 5: Commit** `feat: 檔案層可以讀寫圖片等二進位檔`

### Task 2: 代購項目的 `圖片：` 欄位

**Files:** Create `lib/services/images/image_links.dart`；Modify `lib/services/schema/shopping_list.dart`；Test `test/schema/shopping_list_test.dart`、`test/schema/shopping_migration_test.dart`

**Interfaces — Produces:**

```dart
// image_links.dart
/// 路徑的副檔名是支援的圖片
bool isImagePath(String path);

// shopping_list.dart
/// ShoppingItem 與 ShoppingDraft 都加：圖片連結的路徑（不含 `![[ ]]`、`|尺寸`），依出現順序，預設 const []
final List<String> images;
/// ShoppingDraft：只換圖片，其餘照舊
ShoppingDraft withImages(List<String> value);
```

`_Field.image(['圖片', '參考圖片'])` 放在 `url` 後面。

- [ ] **Step 1: 寫失敗的測試**（group「圖片」）。

```dart
const text =
    '- [ ] 退熱貼\n'
    '  - 委託：小明\n'
    '  - 圖片：![[附件/代購/a.jpg]]\n'
    '  - 圖片：[[b.PNG|300]] ![[c.webp]]\n'
    '  - 圖片：小明會傳\n'
    '  - 圖片：https://example.com/d.jpg\n';
```

  - 「讀取」：`images` 等於 `['附件/代購/a.jpg', 'b.PNG', 'c.webp']`；`notes` 等於 `['圖片：小明會傳', '圖片：https://example.com/d.jpg']`；`圖片：[[別的筆記]]` 也進 `notes`。
  - 「改別的欄位、標記已收款：圖片行不變」：`setShoppingItem(body, 0, ShoppingDraft.fromItem(item).withReceived(true))` 的結果等於原文加一行 `  - 已收款：是`（位置依現有規則，在最後一個認得的欄位後）。
  - 「移除一張」：去掉 `c.webp` 後，那一行變成 `  - 圖片：![[b.PNG]]`，其他行不變。
  - 「移除全部」：三個圖片連結都不在了，`圖片：小明會傳` 與網址那兩行還在。
  - 「新增」：沒有圖片的項目加 `['附件/代購/x.jpg', '附件/代購/y.jpg']`，得到兩行 `  - 圖片：![[…]]`；新項目同時有網址時，圖片行在網址後面。
  - 搬移（`shopping_migration_test.dart`）「圖片行跟著搬」：來源沒有 `a.jpg`，目標含原本的圖片行。
- [ ] **Step 2: 確認失敗。** `flutter test test/schema/shopping_list_test.dart test/schema/shopping_migration_test.dart`
- [ ] **Step 3: 實作。** 連結用 `parseLinktext` 拆（`services/wikilink/wikilink_resolver.dart`），只取 `isImagePath(target.path)` 的。`setShoppingItem` 裡 `網址` 的整組比對改成兩個欄位共用：給一行的值，回傳該行有哪些項目；沒有項目的行原樣保留（移除全部時也一樣）。寫入格式 `![[路徑]]`。檢查 `withReceived`、`fromItem` 都帶上 `images`。
- [ ] **Step 4: 確認通過。** 同 Step 2 的指令。
- [ ] **Step 5: Commit** `feat: 代購項目認得圖片欄位`

### Task 3: 處理圖片與存檔

**Files:** Create `lib/services/images/image_processing.dart`、`lib/services/images/image_files.dart`；Modify `pubspec.yaml`（`flutter pub add image`）；Test `test/images/image_processing_test.dart`、`test/images/image_files_test.dart`

**Interfaces:**
- Consumes: Task 1 的 `createBytesIfMissing`。
- Produces:

```dart
const int maxImageSide = 1600;
/// 轉正、縮小、補白底，輸出沒有 EXIF 的 JPEG。讀不出來時丟例外。
Future<Uint8List> processImage(Uint8List source);

const String shoppingImageFolder = '附件/代購';
/// 依序寫進 [folder]，回傳各自的路徑（給 `![[…]]` 用）。任一張失敗就丟例外。
/// 資料夾由呼叫的人決定：這次只有代購，之後行程、景點要加圖時可以沿用。
Future<List<String>> saveImages({
  required VaultStorage storage,
  required String folder,
  required String name,
  required List<Uint8List> images,
  required DateTime now,
});
```

- [ ] **Step 1: 寫失敗的測試。** 來源圖在測試裡用 `image` 套件產生；`processImage` 在 `testWidgets` 的 `tester.runAsync` 裡呼叫；輸出用 `img.decodeJpg` 檢查。
  - 「直拍照片轉正」：400×200、左半藍右半紅、`exif.imageIfd.orientation = 6` → 輸出 200×400，上方是藍色、下方是紅色（色值誤差 10 以內）。
  - 「去掉 EXIF」：來源設 `exif.gpsIfd['GPSLatitudeRef']`，先確認來源位元組含 `Exif`，輸出不含 `Exif`。
  - 「縮小」：3200×2400 → 1600×1200；800×600 → 800×600。
  - 「極細長」：4000×1 → 1600×1。
  - 「透明補白」：全透明 PNG → 中央像素接近白色（各色 ≥ 250）。
  - 「不是圖片」：`Uint8List.fromList([1, 2, 3])` → `throwsA(anything)`。
  - 存檔「檔名與順序」：`folder: shoppingImageFolder`、`name: '退熱貼'`、`now: DateTime(2027, 1, 2, 15, 30, 12)`、兩張 → `['附件/代購/退熱貼-20270102-153012.jpg', '附件/代購/退熱貼-20270102-153012-2.jpg']`，內容各自正確。
  - 存檔「撞名不覆蓋」：第一個檔名已存在 → 用 `-2`，原檔內容不變。
  - 存檔「特殊字元」：`name: '[A]|B#1/2'` → 檔名部分等於 `safeFileStem('[A]|B#1/2')` 加時間，而且 `parseLinktext(path).path == path`。
- [ ] **Step 2: 確認失敗。** `flutter test test/images`
- [ ] **Step 3: 實作。** 已用探測程式確認可行的做法：`ui.instantiateImageCodecWithSize` 解碼（會套用方向，`getTargetSize` 拿到的是轉正後的尺寸；兩邊都 `max(1, …)`），用 `ui.PictureRecorder` 畫在白底上，取 `rawRgba`，再交給 `runInBackground`（`lib/utils/background.dart`）跑 `img.encodeJpg(quality: 85)`。`ui.Image`、codec 用完 `dispose`。檔名用現有的 `safeFileStem`。
- [ ] **Step 4: 確認通過。** `flutter test test/images`
- [ ] **Step 5: Commit** `feat: 圖片縮小、轉正、去除位置資訊後存進旅途資料夾`

### Task 4: 顯示圖片的共用元件與全螢幕

**Files:** Create `lib/providers/vault_image_provider.dart`、`lib/widgets/common/app_image.dart`、`lib/views/common/image_viewer_screen.dart`；Modify 兩份 `.arb`；Test `test/app_image_test.dart`

**Interfaces:**
- Consumes: Task 1 `readBytes`。
- Produces:

```dart
const int maxVaultImageBytes = 30 * 1024 * 1024;
/// 依路徑讀圖；檔案的修改時間或大小變了就重讀。太大或讀不到時是 error。
final vaultImageProvider = FutureProvider.autoDispose.family<Uint8List, String>(...);

sealed class AppImage {}
class VaultAppImage extends AppImage { final String link; final String? sourcePath; }
class MemoryAppImage extends AppImage { final Uint8List bytes; }

/// 載入中留空位；找不到、讀不出來顯示破圖圖示（key: `image-broken`），[showName] 時加上檔名
class AppImageView extends ConsumerWidget {
  const AppImageView({super.key, required this.image, this.fit = BoxFit.contain, this.cacheWidth, this.showName = false});
}

/// 方形縮圖：第一張，[images] 超過一張時右下角顯示張數；點了開全螢幕
class ImageThumbnail extends StatelessWidget {
  const ImageThumbnail({super.key, required this.images, required this.title, this.size = 48, this.initial = 0, this.showCount = true});
}

Future<void> openImageViewer(BuildContext context, {required String title, required List<AppImage> images, int initial = 0});
```

新文字：`imageNotFound`「找不到圖片：{name}」、`imageOpenFull`「放大圖片」（縮圖的 tooltip 與語意標籤）、`imageViewerCount`「{index}／{total}」。英文：`Image not found: {name}`、`View image`、`{index} / {total}`。

- [ ] **Step 1: 寫失敗的測試。** 暫存資料夾放 1×1 PNG，`syncVaultOverride`。
  - 「找得到：顯示圖片」：`VaultAppImage('a.png')`，檔案在 `附件/a.png` → 有 `Image`，沒有 `image-broken`。
  - 「找不到：顯示圖示與檔名」：全螢幕顯示 `找不到圖片：x.jpg`。
  - 「太大不讀」：用 `SyncVaultStorage` 子類別讓清單回報 `size: maxVaultImageBytes + 1`，`readBytes` 被呼叫就 `fail`；畫面是 `image-broken`。
  - 「檔案換了會重讀」：改寫檔案並改修改時間、`updateNotes()` 後，provider 的值是新內容。
  - 「縮圖：三張顯示 3，一張不顯示數字」。
  - 「全螢幕：點縮圖開啟，標題是品名，左滑後 `1／3` 變 `2／3`，返回鍵關閉」。
- [ ] **Step 2: 確認失敗。** `flutter test test/app_image_test.dart`
- [ ] **Step 3: 實作。** provider 用 `allVaultEntriesProvider.selectAsync` 只看那個檔案的 `(modifiedMs, size)`，別的檔案變動不重讀。`AppImageView` 用 `wikiLinkIndexProvider` 的 `resolve(link, sourcePath: …)` 找路徑；`Image.memory` 加 `gaplessPlayback` 與 `errorBuilder`（解不開也顯示破圖）。縮圖的 `cacheWidth` 是 `size × devicePixelRatio`。全螢幕用 root navigator、黑底 `Scaffold`、`PageView` 加 `InteractiveViewer`（`maxScale: 5`）；放大時停用左右滑，換頁時恢復原尺寸。
- [ ] **Step 4: 確認通過。** `flutter gen-l10n`，再跑 `flutter test test/app_image_test.dart test/i18n_coverage_test.dart`
- [ ] **Step 5: Commit** `feat: 顯示旅途資料夾裡的圖片，可全螢幕放大`

### Task 5: 清單、單日頁、景點頁的縮圖

**Files:** Modify `lib/views/itinerary/shopping_list_screen.dart`（`_ItemTile`）、`lib/widgets/itinerary/shopping_line.dart`、`day_shopping_box.dart`、`lib/widgets/location/place_shopping_box.dart`；Test `test/shopping_images_test.dart`（新）

**Interfaces:**
- Consumes: Task 2 `ShoppingItem.images`、Task 4 `ImageThumbnail`、`VaultAppImage`。
- Produces: `ShoppingLine` 與 `_ItemTile` 多一個 `required String sourcePath`（項目所在筆記，取 `note.filePath`）。縮圖 key：`shopping-thumb-<index>`（清單）、`shopping-line-thumb-<品名>`（卡片）。

- [ ] **Step 1: 寫失敗的測試。**
  - 「有圖的列有縮圖，沒圖的列沒有」。
  - 「點縮圖開全螢幕，不開編輯面板；點品名開編輯面板」。
  - 「360×800、字級 1.3：有圖、已買、有委託人、有景點、有網址」：`tester.takeException()` 是 null，品名 `Text` 的寬度 ≥ 120，三顆按鈕都點得到。
  - 「找不到圖片檔：縮圖位置是破圖圖示，列的其他功能正常」。
  - 「單日頁、景點詳情的卡片」：有圖的品項有縮圖，點了開全螢幕，不會進代購清單。
- [ ] **Step 2: 確認失敗。** `flutter test test/shopping_images_test.dart`
- [ ] **Step 3: 實作。** `leading` 放勾選框加縮圖。有圖而且右側按鈕有兩顆以上時，按鈕移到說明文字下面一列，其餘情況維持在右側（沒圖的列和現在完全一樣）。`ShoppingLine` 的縮圖放最前面，`size: 40`。
- [ ] **Step 4: 確認通過。** `flutter test test/shopping_images_test.dart test/shopping_screen_test.dart test/shopping_place_link_test.dart test/shopping_settlement_test.dart test/day_screen_test.dart`
- [ ] **Step 5: Commit** `feat: 代購清單與代購卡片顯示參考圖片`

### Task 6: 編輯面板加圖與存檔

**Files:** Create `lib/providers/image_picking_provider.dart`；Modify `pubspec.yaml`（`flutter pub add image_picker`）、`lib/widgets/itinerary/shopping_edit_sheet.dart`、`lib/views/itinerary/shopping_actions.dart`、兩份 `.arb`；Test `test/shopping_images_test.dart`

**Interfaces:**
- Consumes: Task 2 `withImages`、Task 3 `processImage`、`saveImages`、Task 4 `ImageThumbnail`、`MemoryAppImage`。
- Produces:

```dart
/// 相簿可多選；拍照一張。取消是空清單。
typedef ImagePicking = Future<List<XFile>> Function({required bool camera});
final imagePickingProvider = Provider<ImagePicking>(...); // ImagePicker().pickMultiImage / pickImage
final imageProcessingProvider = Provider<Future<Uint8List> Function(Uint8List)>((ref) => processImage);

// ShoppingEditResult.save 多一個參數；draft.images 是保留的舊圖
final List<Uint8List> newImages; // 預設 const []
// showShoppingEditSheet 多一個參數
String? sourcePath
```

Key：`shopping-images-gallery`、`shopping-images-camera`、`shopping-image-<n>`、`shopping-image-remove-<n>`（n 從 0，舊圖在前、新圖在後）。

新文字：`shopImages`「圖片」、`shopImageGallery`「從相簿選」、`shopImageCamera`「拍照」、`shopImageRemove`「移除圖片」、`shopImageFailed`「{count} 張圖片讀不出來，沒有加入」、`shopImagePickFailed`「無法開啟相簿或相機」、`shopImageSaveFailed`「圖片沒有存成功，代購項目沒有變更」。英文：`Images`、`Choose from gallery`、`Take photo`、`Remove image`、`{count} image(s) could not be read and were not added`、`Could not open the gallery or camera`、`Images could not be saved; the item was not changed`。

- [ ] **Step 1: 寫失敗的測試。** 用假的 `imagePickingProvider`（`XFile.fromData`）與 `imageProcessingProvider`。
  - 「加兩張再儲存」：`附件/代購/` 有兩個檔案，筆記多兩行 `圖片：![[…]]`，路徑和檔案一致，其他行不變。
  - 「新增品項時加圖」：還沒有代購筆記時，筆記與圖片都建立了。
  - 「移除舊圖」：按 ✕ 儲存後那一行不見，圖片檔還在。
  - 「取消」：加圖後按取消，`附件` 資料夾不存在，筆記不變。
  - 「圖片寫失敗」：`SyncVaultStorage` 子類別的 `createBytesIfMissing` 丟例外 → 筆記不變，畫面顯示 `shopImageSaveFailed` 的文字。
  - 「一張讀不出來」：三張裡第二張處理時丟例外 → 面板剩兩張，提示「1 張圖片讀不出來，沒有加入」。
  - 「處理中」：處理用 `Completer` 卡住時有進度圈、「儲存」不能按；完成後可以按。
  - 「處理中關掉面板」：關閉後才完成 `Completer`，`takeException()` 是 null，沒有寫檔。
  - 「標記已收款後圖片還在」：在清單按收款鈕，筆記的圖片行不變。
- [ ] **Step 2: 確認失敗。** `flutter test test/shopping_images_test.dart`
- [ ] **Step 3: 實作。** 圖片區放在 `shopping-urls` 下面，用 `Wrap` 排 72px 縮圖。選到的檔案一張一張讀取與處理，不要同時讀進全部原圖；每個 `await` 後檢查 `mounted`。`ShoppingActions.edit`、`add` 在任何筆記寫入（含 `createShoppingNote`）之前先呼叫 `saveImages`（`now: DateTime.now()`），成功後用 `draft.withImages([...draft.images, ...paths])`；失敗用 `reportEditError` 加 `shopImageSaveFailed` 後直接返回。按下刪除時忽略新圖。
- [ ] **Step 4: 確認通過。** `flutter gen-l10n`，再跑 `flutter test test/shopping_images_test.dart test/shopping_screen_test.dart test/i18n_coverage_test.dart`
- [ ] **Step 5: 確認 Android 建得起來、沒有多要權限。** `flutter build apk --debug`；成功後 `grep -c 'android.permission.CAMERA\|READ_MEDIA_IMAGES\|READ_EXTERNAL_STORAGE' build/app/intermediates/merged_manifests/debug/*/AndroidManifest.xml` 是 0（路徑不同時用 `find build/app/intermediates -name AndroidManifest.xml -path '*merged_manifests*'`）。
- [ ] **Step 6: Commit** `feat: 代購項目可以從相簿或相機加參考圖片`

### Task 7: 一般筆記的 `![[圖片]]`

**Files:** Modify `lib/services/wikilink/wikilink_preprocessor.dart`、`lib/widgets/markdown/safe_content.dart`、`vault_markdown.dart`、`lib/views/itinerary/itinerary_detail_screen.dart`（呼叫 `safeContentConfigs` 的地方）；Test `test/wikilink_preprocessor_test.dart`、`test/markdown_remote_content_test.dart`

**Interfaces:**
- Consumes: Task 2 `isImagePath`、Task 4 `AppImageView`、`openImageViewer`。
- Produces: `safeContentConfigs(BuildContext context, MarkdownConfig base, {required String? sourcePath})`。

- [ ] **Step 1: 寫失敗的測試。**
  - 前處理：`![[附件/地 圖(1).png|300]]` → `![地 圖(1).png](<encodeWikiLinkHref 的結果>)`，顯示名稱經過現有的 `_escape`；`![[川越#交通|300]]`、程式碼區塊裡的 `![[a.png]]`、`\![[a.png]]` 都不變。現有「嵌入」測試裡的 `![[地圖.png]]` 移到新測試，因為行為改了。
  - 畫面：`![[a.png]]` 找得到 → 有 `AppImageView`，高度 ≤ 240，點了開全螢幕；找不到 → 顯示 `找不到圖片：a.png`；`![x](https://example.com/a.png)` 仍要點了才載入（現有測試照樣通過）。
- [ ] **Step 2: 確認失敗。** `flutter test test/wikilink_preprocessor_test.dart test/markdown_remote_content_test.dart`
- [ ] **Step 3: 實作。** `_convertLine` 對 `embed` 先看是不是圖片，是才轉換。`ImgConfig` 的 builder 用 `decodeWikiLinkHref(url)` 分辨：解得開就是資料夾裡的圖，外面包 `ConstrainedBox(maxHeight: 240)`；否則走原本的 `_NoteImage`。
- [ ] **Step 4: 確認通過。** 同 Step 2，再加 `flutter test test/vault_markdown_test.dart`
- [ ] **Step 5: Commit** `feat: 筆記裡的 ![[圖片]] 直接顯示`

### Task 8: 範例旅途、說明、完整驗證

**Files:** Create `docs/sample-trip/附件/代購/退熱貼-20270102-153012.jpg`；Modify `docs/sample-trip/代購清單.md`、`docs/sample-trip.md`、`test/sample_trip_test.dart`、`docs/writing-guide.md`、`README.md`、`docs/device-verification.md`

- [ ] **Step 1: 寫失敗的測試**（`sample_trip_test.dart` 的「代購清單」group）「退熱貼有參考圖片，檔案存在」：`images` 等於 `['附件/代購/退熱貼-20270102-153012.jpg']`；`File('$_dir/${images.single}')` 存在、小於 100 KB、`img.decodeJpg` 解得開。
- [ ] **Step 2: 確認失敗。** `flutter test test/sample_trip_test.dart`
- [ ] **Step 3: 加圖片與欄位。** 圖片用一次性腳本以 `image` 套件畫（600×400，藍色藥盒的簡單圖形，不含真實品牌），腳本不進 repo。`- 圖片：![[…]]` 放在退熱貼的 `網址：` 後面。
- [ ] **Step 4: 改說明。**
  - `docs/sample-trip.md`：代購那列補 `圖片：` 與「退熱貼有一張示意圖」。
  - `docs/writing-guide.md`「代購」：範例加圖片行；說明可多行、檔案放 `附件/代購/`、移除圖片不刪檔、沒有連結的行原樣保留、匯出不帶圖；一般筆記的 `![[圖片]]` 會直接顯示。
  - `README.md`：代購那項補參考圖片；「markdown 檔案瀏覽」補 `![[圖片]]`。
  - `docs/device-verification.md` 新增第 67 節「代購參考圖片」，註明只有測試驗證過，項目：一次選多張；拍照；直拍照片方向正確；拍帶位置的照片，輸出檔沒有 GPS；HEIC；飛航模式看得到圖；同步到電腦後 Obsidian 看得到；在 Obsidian 加圖後 app 看得到；VPS 排除圖片後「資料到幾點」照常更新；50 筆有圖時捲動順暢；沒有跳出相簿或相機權限要求。
- [ ] **Step 5: 完整驗證。** `dart format lib test`、`flutter analyze`（No issues found）、`flutter test`（全部通過）。
- [ ] **Step 6: Commit** `docs: 範例旅途與說明加上代購參考圖片`
- [ ] **Step 7: 回報時說明哪些還沒有實機驗證**，列出第 67 節的項目。

# AI 協作連結的網站檔案

AI 給的連結是 `https://nickbanana.github.io/trip#…`。Android 要先確認這個網域屬於蕉遊，點連結才會直接開 app；`site/` 就是確認用的檔案。

## 第一次設定

1. 在 GitHub 建立**公開** repo，名稱要剛好是 `nickbanana.github.io`。
2. 把 `site/` **裡面**的東西放到 repo 根目錄，包含隱藏的 `.nojekyll` 與 `.well-known/`（少了 `.nojekyll`，`.well-known/` 不會發布）。
3. repo 的 Settings → Pages：Source 選 Deploy from a branch，分支選 `main`、資料夾選 `/ (root)`。
4. 等一兩分鐘，確認 <https://nickbanana.github.io/.well-known/assetlinks.json> 看得到內容。

## 指紋

`assetlinks.json` 記的是「哪個 app、用哪把金鑰簽的」：

- **正式版** `io.github.nickbanana.vaulttrip`：填 Play Console「應用程式簽署」頁的**應用程式簽署金鑰** SHA-256，不是上傳金鑰。目前依序是傳統金鑰、後量子金鑰、先前的金鑰；三個都要留，裝置會依 Android 版本看到不同的一把。
- **測試版** `io.github.nickbanana.vaulttrip.e2e`：不放。debug 建置也不會自動驗證網域（`build.gradle.kts` 的 `appLinkAutoVerify`），連結一律開正式版。要測連結時用 adb 指定測試版：
  `adb shell "am start -a android.intent.action.VIEW -d 'https://nickbanana.github.io/trip#index' io.github.nickbanana.vaulttrip.e2e"`

換金鑰、換 package 名稱時，要同時更新這裡和 GitHub 上的檔案。

## 檢查手機的驗證狀態

```
adb shell pm verify-app-links --re-verify <package>
adb shell pm get-app-links <package>
```

`nickbanana.github.io: verified` 才是成功。

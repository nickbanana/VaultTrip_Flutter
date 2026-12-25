# vault_trip (蕉遊)

一個將旅遊 markdown 筆記視覺化的 App，依旅途資料夾裡的 `schema.yml` 來分析筆記。

## 目前功能

- 選擇旅途資料夾（Android 以系統資料夾選擇器授權，不需要「所有檔案存取」權限）
- 首次引導：空資料夾可建立 `schema.yml` 與範例筆記；既有資料夾顯示辨識結果
- 以 `schema.yml` 定義筆記結構（沒有時使用內建 schema）
- 首頁：今天／明天的行程
- 行程瀏覽：清單與月曆模式
- 入口：首頁有記帳卡片（今天與旅途合計、記一筆、選日期補記）；行程頁右上角、行程導覽每列有代購清單按鈕，首頁有代購卡片；行程導覽、景點導覽、首頁右下角都有搜尋鈕（點一下搜尋）；代購清單在底部導覽列，待選行程與匯出在行程導覽右上角
- 待選行程：待選資料夾裡一個檔案一個還沒排的行程，依區域分組（景點連結的景點清單，沒有連結時用檔案裡的 `區域：名稱`），可排進某天
- 改期：行程項目可以移到別天（可跨筆記，說明、花費、出門提醒一起搬），或退回待選行程
- 代購：放在旅途共用的獨立筆記 `代購清單.md`，地點可連到景點，景點詳情與單日頁會列出要買的代購；可把行程筆記裡的舊代購項目搬進獨立筆記
- 景點瀏覽（包含地圖）、預算合計、已預約篩選
- 在既有景點清單新增景點（貼上座標或 Google 地圖網址）
- 從 Google 地圖「分享」加入景點（自動帶入名稱與座標）
- 從 Tabelog「分享」加入景點（帶入店名、網址，並從店家頁面取座標）
- 編輯、換區塊、刪除既有景點
- 編輯行程單日內容（block 式）、新增與刪除單日、編輯行程的其他區塊（航班、交通、住宿等）
- 編輯景點清單的文字區塊（如「📝 備註」）
- markdown 檔案瀏覽（支援 `[[ ]]` 內部連結）
- 行程匯出：單日純文字、整份行程（可跨行程筆記、一天一個檔案也能選天）、PDF，欄位可選（時間、備案、訂房代碼、花費、地址與地圖連結等），透過系統分享送出
- 待辦提醒：待辦寫了 `⏰ 日期 時間` 就在那個時間跳出通知（可標日本時間 `JST`）；允許「鬧鐘與提醒」後，螢幕關著也準時
- 桌面小工具：顯示今天的下一個行程，時間到了自動換，點了開那一天
- App 內更新：啟動時檢查 Google Play 有沒有新版，在背景下載、下載完再問要不要重新啟動（設定頁也能手動檢查）；只有從 Play 安裝的版本才有作用

## 未來可加入 TODO

- 路徑安排

## 開發

- 提交前先跑 `dart format lib test`；CI 會用 `--set-exit-if-changed` 檢查，沒排版會失敗。
- 排版 commit 已登記在 `.git-blame-ignore-revs`；本機執行一次 `git config blame.ignoreRevsFile .git-blame-ignore-revs` 即可讓 `git blame` 略過。
- 發布步驟見 [docs/release-ci.md](docs/release-ci.md)。
- 只用測試驗證、還沒在實機試過的功能，列在 [docs/device-verification.md](docs/device-verification.md)；新增功能時若也只在測試裡驗證過，要把驗證項目加進去。
- 用 Obsidian 範本建新旅途（附行前清單範本）見 [docs/trip-template.md](docs/trip-template.md)。
- 範例旅途資料夾（展示所有功能）在 [docs/sample-trip/](docs/sample-trip/)，對照表見 [docs/sample-trip.md](docs/sample-trip.md)。新增功能或調整 `schema.yml` 後要一併更新。

詳細的規劃與順序見 [roadmap.md](roadmap.md)，設計筆記在 [docs/design-notes](docs/design-notes/editor-and-standalone.md)。

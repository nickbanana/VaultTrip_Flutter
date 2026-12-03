# vault_trip (蕉遊)

一個將旅遊 markdown 筆記視覺化的 App，依旅途資料夾裡的 `schema.yml` 來分析筆記。

## 目前功能

- 選擇旅途資料夾（Android 以系統資料夾選擇器授權，不需要「所有檔案存取」權限）
- 首次引導：空資料夾可建立 `schema.yml` 與範例筆記；既有資料夾顯示辨識結果
- 以 `schema.yml` 定義筆記結構（沒有時使用內建 schema）
- 首頁：今天／明天的行程
- 行程瀏覽：清單與月曆模式
- 景點瀏覽（包含地圖）、預算合計、已預約篩選
- 在既有景點清單新增景點（貼上座標或 Google 地圖網址）
- 從 Google 地圖「分享」加入景點（自動帶入名稱與座標）
- 編輯、換區塊、刪除既有景點
- markdown 檔案瀏覽（支援 `[[ ]]` 內部連結）

## 未來可加入 TODO

- 路徑安排
- 手機端新增與編輯行程

詳細的規劃與順序見 [roadmap.md](roadmap.md)，設計筆記在 [docs/design-notes](docs/design-notes/editor-and-standalone.md)。

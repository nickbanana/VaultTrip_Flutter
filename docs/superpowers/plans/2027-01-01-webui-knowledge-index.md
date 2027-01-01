# Open WebUI 知識庫索引 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 讓 Open WebUI 的 AI 知道知識庫的資料到幾點，直接用來回答，不再為了「不確定是否最新」請使用者貼資料。

**Architecture:** VPS 的同步腳本多一個模組：問 Syncthing 狀態、推進各裝置的時間、從遮過的筆記產生索引，最後才匯入。蕉遊只改 Open WebUI 那一段規則。

**Tech Stack:** Python 3 標準函式庫（`unittest`，不加套件）、Dart／Flutter。

**Spec:** `docs/superpowers/specs/2027-01-01-webui-knowledge-index-design.md`

## Global Constraints

- 索引檔名固定 `00-知識庫索引.md`；不含 `v=`、hash、沒遮過的內容。
- 時間寫成 `2027-01-01 15:15 JST（台灣 14:15）`；兩地日期不同時，台灣也寫日期。
- cron 每 5 分鐘、腳本自己用 `fcntl` 加鎖（review 後改，原本是 `flock -n`）；Syncthing 隔 30 秒查兩次；索引沒有變化時滿 15 分鐘才重傳。
- 索引的狀態存 `~/syncthing/.sync_index.json`，不放進 `.sync_state.json`。
- 環境變數：`SYNCTHING_API_KEY`、`SYNCTHING_FOLDER_ID`、`SYNCTHING_PHONE_ID`、`SYNCTHING_PC_ID`；缺任何一個，筆記照常同步，索引寫「狀態不明」。
- 規則版本維持 6，其他 AI 的規則一字不變。
- 腳本在 `G:\work\obsidian_vault_sync_to_webui_dev\`（新資料夾，自己 `git init`）開發。`G:\work\obsidian_vault_sync_to_webui_script\` 可能會同步到 VPS，只在 Task 4 由 Nick 同意後才寫入。
- 這個 repo 是公開的：不寫入網域、金鑰、裝置 ID。

## Review Focus

1. 標題有 `[[清單|別名]]` 或 `|`：表格不能斷欄（Task 1）。
2. 程式碼區塊裡的 `# 註解`：不能當成標題（Task 1）。
3. `.sync_index.json` 壞掉或不存在：當成第一次執行，時間寫「還沒確認過」，筆記照常同步（Task 2）。
4. 上傳索引失敗：舊索引留著，下次一定重試，不等 15 分鐘（Task 2）。
5. 筆記裡本來就有 `00-知識庫索引.md`：不當成筆記上傳，避免出現兩份（Task 2）。

---

### Task 1: 狀態判斷與索引文字（`vault_index.py`）

**Files（在 dev 資料夾）:**
- Create: `vault_index.py`；Test: `test_vault_index.py`
- 從 script 資料夾複製 `sync_to_webui.py`，先單獨 commit 當基準

**Interfaces（Produces）:**

```python
INDEX_NAME = "00-知識庫索引.md"

@dataclass
class Check:                    # 兩次查詢合併後的結果
    known: bool                 # False：查不到 Syncthing 或沒設定
    online: dict[str, bool]     # {"手機": True, "電腦": False}；兩次都連線且 remoteState 是 valid
    need: int                   # 兩次 needTotalItems 取較大的

def check_syncthing(env, get, sleep=time.sleep) -> Check
    # get(path: str) -> dict，負責 HTTP 與 X-API-Key；任何例外都回 known=False
def advance(previous: dict[str, str], check: Check, started: datetime, failed: list[str]) -> dict[str, str]
    # 裝置 → ISO 時間；沒確認過的裝置不放
def summarize(text: str) -> tuple[list[tuple[date, date]], list[str]]
    # 遮過的文字 → 連續日期範圍、標題名稱
def build_index(started, check, confirmed, failed, conflicts, notes) -> str
    # notes: {相對路徑: (遮過的文字, 最後修改 datetime)}
```

- [ ] **Step 1: 寫測試**（`T` 是 2027-01-01 06:15 UTC，`OLD` 是較早的 ISO 時間）

```python
OK = Check(True, {"手機": True, "電腦": False}, 0)

def test_advance(self):
    old = {"手機": OLD, "電腦": OLD}
    self.assertEqual(advance(old, OK, T, []), {"手機": T.isoformat(), "電腦": OLD})
    self.assertEqual(advance(old, OK, T, ["a.md"]), old)                       # 匯入失敗
    self.assertEqual(advance(old, Check(True, OK.online, 2), T, []), old)      # 還在傳
    self.assertEqual(advance(old, Check(False, {}, 0), T, []), old)            # 狀態不明
    self.assertEqual(advance({}, Check(False, {}, 0), T, []), {})

def test_summarize(self):
    text = "## 📋 行程概要\n### 📆 2027/03/12（五）\n### 📆 2027/03/13（六）\n### 📆 2027/03/16（二）\n```\n# 註解\n```\n## 🛏️ 住宿\n### 2027/02/30\n"
    days, names = summarize(text)
    self.assertEqual(days, [(date(2027,3,12), date(2027,3,13)), (date(2027,3,16), date(2027,3,16))])
    self.assertEqual(names, ["📋 行程概要", "🛏️ 住宿", "2027/02/30"])
```

`check_syncthing` 用假的 `get`，各一個測試：兩次都正常；第二次斷線 → 不在線；`remoteState` 是 `paused` → 不在線；第一次 0、第二次 3 → `need == 3`；`get` 丟例外 → `known is False`；缺環境變數 → `known is False` 且沒呼叫 `get`；`sleep` 剛好以 30 呼叫一次。

`build_index`：
- `T` 輸出 `2027-01-01 15:15 JST（台灣 14:15）`；15:30 UTC 輸出 `2027-01-02 00:30 JST（台灣 2027-01-01 23:30）`。
- 沒確認過的裝置：`電腦：還沒確認過，離線`；狀態不明：`手機：已同步到 …，狀態不明`，`還沒收完：不明`。
- 標題 `[[景點|別名]]` 輸出後該列仍是 4 欄（`|` 轉成 `\|`）。
- 名稱超過 60 個時列前 60 個，加 `…共 N 個`。
- 兩個資料夾有同名檔案時都寫相對路徑，否則只寫檔名。
- 讀 `docs/sample-trip/*.md`（路徑由環境變數 `SAMPLE_TRIP` 給，沒有就 skip），經 `redact` 後產生索引：含 `淺草寺`，不含任何被 `CODE`、`CLIENT` 遮掉的值。

- [ ] **Step 2:** `python -m unittest -v`，預期因為沒有 `vault_index` 而 FAIL。
- [ ] **Step 3: 實作**。版面與固定文字照設計第 1 節。API：`/rest/system/connections` 的 `connections[id].connected`、`/rest/db/completion?folder=&device=` 的 `remoteState`、`/rest/db/status?folder=` 的 `needTotalItems`；folder 與 device 要做網址編碼。
- [ ] **Step 4:** `python -m unittest -v`，預期全部 PASS。
- [ ] **Step 5:** commit `feat: 產生知識庫索引`。

### Task 2: 接進 `sync_to_webui.py`

**Files（在 dev 資料夾）:** Modify: `sync_to_webui.py`；Test: `test_sync.py`

**Interfaces:**
- Consumes: Task 1 全部。
- Produces:

```python
INDEX_STATE_FILE = Path.home() / "syncthing" / ".sync_index.json"
# {"file_id", "stale": [], "confirmed": {}, "signature", "uploaded_at"}
def sync_notes(notes, state) -> tuple[int, list[str]]      # 原本 main 的迴圈；回傳變動數、失敗的相對路徑
def publish_index(text, signature, now, force) -> bool     # 有上傳才回 True
def main(now=None, sleep=time.sleep) -> int
```

`signature` 是索引去掉所有時間後的內容雜湊（在線狀態、未收完、失敗、衝突、檔案表）。先加新索引、存狀態，再刪舊的；刪不掉的留在 `stale` 下次再試。

- [ ] **Step 1: 寫測試**。以暫存資料夾取代路徑常數，用記錄呼叫順序的假 `call` 取代 Open WebUI：
  - 筆記都加進知識庫後才上傳索引；索引的 ID 不在 `.sync_state.json`，第二次執行也沒有被移除。
  - 沒有變化：14 分鐘後不重傳，15 分鐘後重傳；手機變離線則馬上重傳。
  - 一份筆記匯入失敗：手機的時間不動，索引列出檔名，回傳 1。
  - 檢查時間與推進的時間都是讀檔**前**的 `now`。
  - 上傳索引失敗：舊的 `file_id` 保留、沒有呼叫刪除、回傳 1，下次執行會重試。
  - `.sync_index.json` 是壞掉的 JSON：筆記照常同步，仍會上傳索引。
  - 筆記資料夾裡有 `00-知識庫索引.md`：不在 `collect()` 的結果。
  - 沒有筆記時維持原本行為：不做任何事，回傳 1。
- [ ] **Step 2:** `python -m unittest -v`，預期 `test_sync` FAIL。
- [ ] **Step 3: 實作**。衝突檔名稱另外收集給索引用，仍不上傳。沿用原本的遮罩、`add_to_knowledge`、`remove_from_knowledge`，不改。
- [ ] **Step 4:** `python -m unittest -v`，預期全部 PASS。
- [ ] **Step 5:** commit `feat: 同步完成後匯入知識庫索引`。

### Task 3: 蕉遊的 Open WebUI 規則

**Files:**
- Modify: `lib/services/ai/ai_guide.dart`（`hasKnowledgeBase` 的開頭那段）、`docs/sample-trip.md`、`docs/device-verification.md`（第 63 節）、`roadmap.md`（Open WebUI 那列）
- Test: `test/ai/ai_guide_test.dart:157`、`test/sample_trip_test.dart`

在分支 `feat/webui-knowledge-index` 做，設計與計畫文件一起 commit。

- [ ] **Step 1: 改測試**。拿掉 `可能有延遲`，改成：

```dart
expect(guide, contains('{{CURRENT_DATETIME}}（{{CURRENT_TIMEZONE}}）'));
expect(at('1. 對話裡貼的'), lessThan(at('`00-知識庫索引.md`')));
expect(guide, contains('不必確認是不是最新'));
expect(guide, contains('超過 1 小時'));
expect(guide, contains('只有要輸出修改、知識庫沒有、我說剛改過時，才請我提供。'));
expect(guide, contains('不確定資料時間'));
expect(guide.length, lessThanOrEqualTo(3100));
```

迴圈裡加上：其他 AI 不含 `CURRENT_DATETIME`。`sample_trip_test.dart` 檢查 `docs/sample-trip.md` 提到 `00-知識庫索引.md`。

- [ ] **Step 2:** `flutter test test/ai/ai_guide_test.dart test/sample_trip_test.dart`，預期 FAIL。
- [ ] **Step 3: 換成這段文字**（「我說的和資料對不上時」那段與第 3 節不變）：

```text
現在時間：{{CURRENT_DATETIME}}（{{CURRENT_TIMEZONE}}）

你協助我規劃旅途。資料在手機 app「蕉遊」裡，會自動同步到你的知識庫。依這個順序找資料：

1. 對話裡貼的蕉遊資料：有就直接用，和知識庫不同時以這份為準，不用再查。
2. 知識庫：對話裡沒有就查。先找檔名 `00-知識庫索引.md`，再依它讀對應檔案裡完整的那一天或景點，不要只看片段。
3. 都沒有：用連結請我提供，不要猜。

知識庫查得到就直接回答，不必確認是不是最新，也不要為此請我貼。索引的檢查時間或手機的同步時間離現在超過 1 小時（先換算時區），照樣回答，加一句「手機資料到 … 為止」。找不到索引就直接查，註明不確定資料時間。
只有要輸出修改、知識庫沒有、我說剛改過時，才請我提供。
```

第 63 節加實機項目：重新複製規則後問行程不會要資料、斷線超過 1 小時會註明時間、要修改時才要資料。

- [ ] **Step 4:** `dart format lib test`、`flutter analyze`、`flutter test`，預期沒有錯誤、全部 PASS。
- [ ] **Step 5:** commit `feat: Open WebUI 規則先讀知識庫索引，不必證明最新也能回答`。

### Task 4: 上線（Nick 同意後）

- [ ] **Step 1:** 備份現有的 `sync_to_webui.py` 到 dev 資料夾；先放 `vault_index.py`，再放 `sync_to_webui.py`（順序反過來，cron 可能剛好找不到模組）。
- [ ] **Step 2:** 給 Nick VPS 的操作說明：在哪裡找 Syncthing 的 API key、資料夾 ID、裝置 ID；怎麼加環境變數；cron 的時間換成 `*/5 * * * *`，指令照舊。金鑰由 Nick 自己填。
- [ ] **Step 3:** Nick 手動跑一次，確認 log 是 `同步完成！`，知識庫裡只有一份 `00-知識庫索引.md`，手機顯示連線中。
- [ ] **Step 4:** 依設計第 5 節做實際環境驗證。

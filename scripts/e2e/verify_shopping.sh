#!/usr/bin/env bash
# 流程 2（shopping_check_test.dart）之後執行：
# 檢查手機上的 代購清單.md 與 repo 原檔相比，只有「退熱貼」的 [ ] 變成 [x]。
set -euo pipefail
cd "$(dirname "$0")/../.."
DEST=/sdcard/AAA_VaultTripE2E
TMP="$(mktemp -d)"

adb exec-out cat "$DEST/代購清單.md" >"$TMP/after.md"
sed 's/^- \[ \] 退熱貼\r\?$/- [x] 退熱貼/' docs/sample-trip/代購清單.md >"$TMP/expected.md"

if cmp -s "$TMP/after.md" "$TMP/expected.md"; then
  echo "OK：只有退熱貼被勾選"
else
  echo "FAIL：檔案內容與預期不同" >&2
  diff "$TMP/expected.md" "$TMP/after.md" >&2 || true
  exit 1
fi

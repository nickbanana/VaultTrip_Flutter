#!/usr/bin/env bash
# 把 docs/sample-trip/ 放到連線中的手機／模擬器內部儲存空間最上層的 AAA_VaultTripE2E。
# e2e 測試用 SAF 選這個資料夾；它不是你平常的旅途資料夾，重跑會整個覆蓋。
set -euo pipefail
cd "$(dirname "$0")/../.."
DEST=/sdcard/AAA_VaultTripE2E

adb shell rm -rf "$DEST"
adb shell mkdir -p "$DEST"
adb push docs/sample-trip/. "$DEST/"
echo "已放入 $DEST"
adb shell ls -la "$DEST" | head -20

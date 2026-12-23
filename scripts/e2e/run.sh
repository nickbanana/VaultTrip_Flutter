#!/usr/bin/env bash
# 在已連線的模擬器（或手機）上跑全部 e2e：放範例資料夾 → patrol test → 檢查檔案。
# 失敗時把畫面與 UI 階層存到 e2e-artifacts/，方便調整系統選擇器的文字。
set -uo pipefail
cd "$(dirname "$0")/../.."
export PATH="$PATH:$HOME/.pub-cache/bin"
mkdir -p e2e-artifacts

dump_ui() {
  adb exec-out screencap -p >e2e-artifacts/screen.png || true
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb exec-out cat /sdcard/ui.xml >e2e-artifacts/ui.xml 2>/dev/null || true
  adb logcat -d -t 500 >e2e-artifacts/logcat.txt 2>/dev/null || true
}

scripts/e2e/seed.sh || exit 1

if ! patrol test --verbose 2>&1 | tee e2e-artifacts/patrol.log; then
  dump_ui
  exit 1
fi
scripts/e2e/verify_shopping.sh || { dump_ui; exit 1; }

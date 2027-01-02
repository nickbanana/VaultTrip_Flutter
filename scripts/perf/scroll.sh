#!/usr/bin/env bash
# 量目前畫面捲動時的掉格：在手機上自動來回捲動，從 SurfaceFlinger 讀每一格的顯示時間。
# 用 profile 建置量（debug 版本身就慢，數字沒有參考價值），說明見 docs/e2e.md。
# 用法：先在手機上打開要量的畫面並捲到最上面，再跑 scripts/perf/scroll.sh [來回次數]
set -euo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash 不要改寫手機上的路徑
ROUNDS="${1:-3}"
PKG=io.github.nickbanana.vaulttrip.e2e

if ! adb shell dumpsys window | grep mCurrentFocus | grep -q "$PKG/"; then
  echo "手機上沒有開著測試版（$PKG），或螢幕鎖著" >&2
  exit 1
fi
adb shell dumpsys SurfaceFlinger --timestats -clear -enable >/dev/null
adb shell "
  for r in \$(seq $ROUNDS); do
    for i in 1 2 3 4 5 6; do input swipe 540 1700 540 700 150; sleep 0.5; done
    for i in 1 2 3 4 5 6; do input swipe 540 700 540 1700 150; sleep 0.5; done
  done"
STATS="$(adb shell dumpsys SurfaceFlinger --timestats -dump | tr -d '\r')"
adb shell dumpsys SurfaceFlinger --timestats -disable >/dev/null

# 相鄰兩格的間隔：超過一格半算晚到；超過 50ms 另外列，捲到底停下來也會這樣，要自己判斷
echo "$STATS" | awk -v pkg="$PKG" '
  /^layerName = / { mine = index($0, "SurfaceView[" pkg) > 0 }
  /^displayRefreshRate = / && !hz { hz = $3 }
  mine && /^averageFPS/ { fps = $3 }
  mine && /^present2present histogram/ { getline; found = 1
    for (i = 1; i <= NF; i++) { split($i, kv, "ms=")
      n += kv[2]
      if (kv[1] > 50) gaps += kv[2]
      else if (kv[1] > 1500 / hz) late += kv[2]
    } }
  END {
    if (!found || !n) { print "沒有讀到測試版的畫面資料" > "/dev/stderr"; exit 1 }
    printf "螢幕 %d Hz，平均 %s fps，共 %d 格\n", hz, fps, n
    printf "晚到 %d 格（%.1f%%）\n", late, 100 * late / n
    printf "超過 50ms 的空檔 %d 次（捲到底停下來，或卡住）\n", gaps
  }'

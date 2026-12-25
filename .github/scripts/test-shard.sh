#!/usr/bin/env bash
# 列出第 <index> 份（從 1 起算，共 <total> 份）要跑的測試檔，一行一個。
#
# 用法：.github/scripts/test-shard.sh <index> <total>
#
# 不用 `flutter test --total-shards`：它按測試分，每一份仍要編譯全部測試檔。
# 這裡按檔案分：估計最久的先放，每次放進目前最輕的一份。testWidgets 比一般
# test 慢得多，所以權重較高。估計只影響平均程度，每個檔案一定剛好落在一份。
set -euo pipefail
index=$1 total=$2

cd "$(dirname "$0")/../.."
find test -name '*_test.dart' -type f | LC_ALL=C sort | tr '\n' '\0' |
  xargs -0 awk '
    FNR == 1 { file[++n] = FILENAME; weight[n] = 15 }
    /testWidgets\(/ { weight[n] += 10; next }
    /(^|[^A-Za-z_])test\(/ { weight[n] += 1 }
    END { for (i = 1; i <= n; i++) print weight[i], file[i] }
  ' |
  LC_ALL=C sort -k1,1nr -k2 |
  awk -v index_="$index" -v total="$total" '
    {
      best = 1
      for (i = 2; i <= total; i++) if (load[i] + 0 < load[best] + 0) best = i
      load[best] += $1
      if (best == index_) { sub(/^[0-9]+ /, ""); print; n++ }
    }
    # 空清單會讓 flutter test 改跑全部，直接視為設定錯誤
    END { if (!n) { print "第 " index_ " 份沒有測試檔" > "/dev/stderr"; exit 1 } }
  '

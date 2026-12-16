# 字型

`NotoSansTC-Regular-subset.ttf`：Noto Sans TC（SIL Open Font License 1.1，授權全文見 `OFL-NotoSansTC.txt`）的 Regular 字重子集，只給匯出 PDF 嵌入用，不是 App 介面字型。

來源：google/fonts 的 `ofl/notosanstc/NotoSansTC[wght].ttf`（可變字型），固定 wght=400，保留 ASCII、標點、假名、全形字元，以及 Big5 與 Shift_JIS 涵蓋的漢字（約 1.6 萬字），其餘字元略去（PDF 找不到字元時會顯示空白）。
重新產生：用 fonttools 的 `instantiateVariableFont` 固定字重，再用 `fontTools.subset` 依上述字元集裁切。

## NotoSansJP-Regular-fallback.ttf

Noto Sans JP（SIL Open Font License 1.1，授權全文見 `OFL-NotoSansJP.txt`）Regular 字重，只留 **Noto Sans TC 子集沒有的字**（日文漢字的字形，例如「区」，以及 JIS／GB2312 涵蓋但台灣字型沒有的字，約 3400 字），當 PDF 的備用字型；TC 字型優先。

來源：google/fonts 的 `ofl/notosansjp/NotoSansJP[wght].ttf`，固定 wght=400，用 `fontTools.subset` 裁切成「cp932、Shift_JIS-2004、EUC-JP（含 JIS X 0212、0213）、GB2312 的字，扣掉 TC 子集已有的」。

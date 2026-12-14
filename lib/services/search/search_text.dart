/// 搜尋用的文字處理（純 Dart）。
library;

import '../wikilink/wikilink_resolver.dart';

/// 搜尋用的正規化：轉小寫、全形英數與標點轉半形、半形片假名轉全形、
/// 片假名轉平假名。不做繁簡轉換。
///
/// 正常情況下長度與原文相同（一個字對一個字），方便把命中位置對回原文；
/// 半形片假名的濁音、半濁音（ｶﾞ）會合併成一個字，長度因此會變短。
String normalizeSearchText(String text) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    out.writeCharCode(_normalizeRune(rune));
  }
  return _mergeHalfWidthMarks(out.toString()).toLowerCase();
}

int _normalizeRune(int rune) {
  // 全形空白
  if (rune == 0x3000) return 0x20;
  // 全形 ASCII（！～）
  if (rune >= 0xFF01 && rune <= 0xFF5E) return rune - 0xFEE0;
  // 半形片假名（｡-ﾟ）
  final half = _halfWidthKana[rune];
  if (half != null) return half;
  // 片假名（ァ-ヶ）轉平假名
  if (rune >= 0x30A1 && rune <= 0x30F6) return rune - 0x60;
  return rune;
}

/// 半形濁點（ﾞ）、半濁點（ﾟ）在 [_normalizeRune] 後分別是 `゛`（U+309B）、`゜`（U+309C）；
/// 這裡把它們併入前一個假名。
String _mergeHalfWidthMarks(String text) {
  if (!text.contains('゛') && !text.contains('゜')) return text;
  final out = <int>[];
  for (final rune in text.runes) {
    if (out.isNotEmpty && rune == 0x309B) {
      final merged = _dakuten[out.last];
      if (merged != null) {
        out[out.length - 1] = merged;
        continue;
      }
    } else if (out.isNotEmpty && rune == 0x309C) {
      final merged = _handakuten[out.last];
      if (merged != null) {
        out[out.length - 1] = merged;
        continue;
      }
    }
    out.add(rune);
  }
  return String.fromCharCodes(out);
}

// 半形片假名 → 平假名（ｦ=U+FF66 … ﾝ=U+FF9D；ﾞ ﾟ 對應到 ゛ ゜ 之後再併入前一字）
const _halfKanaText =
    'をぁぃぅぇぉゃゅょっーあいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわん゛゜';
final Map<int, int> _halfWidthKana = {
  for (var i = 0; i < _halfKanaText.runes.length; i++)
    0xFF66 + i: _halfKanaText.runes.elementAt(i),
};

final Map<int, int> _dakuten = {
  for (final c in 'かきくけこさしすせそたちつてとはひふへほ'.runes) c: c + 1,
  0x3046: 0x3094, // う → ゔ
};
final Map<int, int> _handakuten = {for (final c in 'はひふへほ'.runes) c: c + 2};

final RegExp _wikilink = RegExp(r'\[\[([^\[\]]*)\]\]');
final RegExp _mdLink = RegExp(r'!?\[([^\[\]]*)\]\([^)]*\)');

/// 把 `[[路徑#標題|顯示文字]]` 與 `[文字](網址)` 換成顯示文字，
/// 搜尋只比對看得到的字，不比對檔案路徑或網址。
String searchableText(String text) => text
    .replaceAllMapped(_wikilink, (m) => parseLinktext(m.group(1)!).displayText)
    .replaceAllMapped(_mdLink, (m) => m.group(1)!);

/// 把查詢字串拆成關鍵字（以空白分隔，全形空白也算），已正規化；全部都要命中。
List<String> searchTerms(String query) => normalizeSearchText(
  query,
).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

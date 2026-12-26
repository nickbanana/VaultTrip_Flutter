import 'dart:convert';

/// FNV-1a 32 位元，8 位小寫十六進位。同樣的內容永遠相同，不能當加密用
String fnv1a(String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(text)) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

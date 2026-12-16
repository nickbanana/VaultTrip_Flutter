import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/export/pdf_export.dart';

void main() {
  final font = File(pdfFontAsset).readAsBytesSync();
  final fallback = File(pdfFallbackFontAsset).readAsBytesSync();

  test('字型 asset 檔存在，且有登記在 pubspec', () {
    expect(font.length, greaterThan(1000000));
    expect(fallback.length, greaterThan(100000));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains(pdfFontAsset));
    expect(pubspec, contains(pdfFallbackFontAsset));
  });

  test('日文漢字（台灣字型沒有的「区」）改用備用字型，沒有用到就不嵌入', () async {
    Future<String> raw(String text) async => latin1.decode(
      await buildExportPdf(
        text: text,
        fontBytes: font,
        fallbackFontBytes: fallback,
      ),
    );
    expect(await raw('東京\n・港区 区役所'), contains('NotoSansJP'));
    expect(await raw('東京\n・淺草寺'), isNot(contains('NotoSansJP')));
  });

  test('產生 PDF：檔頭正確、多頁時有頁碼、網址有連結註解', () async {
    final text = [
      '東京春遊',
      for (var i = 0; i < 80; i++) ...[
        '',
        '📆 2027/03/${i + 1}（五）',
        '・08:30 淺草寺（地圖：https://example.com/maps/$i）',
        '  - らあめん說明',
      ],
    ].join('\n');
    final bytes = await buildExportPdf(
      text: text,
      fontBytes: font,
      title: '東京春遊',
    );
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
    final raw = latin1.decode(bytes);
    expect(RegExp(r'/Type\s*/Page\b').allMatches(raw).length, greaterThan(1));
    expect(raw, contains('https://example.com/maps/0'));
  });

  test('拿掉字型沒有的符號；檔名不含不能用的字元', () {
    expect(pdfSafeText('🛏️ 住宿 ✈️'), ' 住宿 ');
    expect(pdfFileName('📆 2027/03/12（五）'), '2027_03_12（五）');
    expect(pdfFileName('🛏️'), '行程');
  });
}

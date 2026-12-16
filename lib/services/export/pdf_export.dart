import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// 字型裡沒有的符號（emoji、圖示）會變成空白方塊，輸出 PDF 前先拿掉
final RegExp _unsupported = RegExp(
  '[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}]',
  unicode: true,
);

final RegExp _url = RegExp(r'https?://[^\s，、）)]+');

/// 內嵌字型的 asset 路徑
const String pdfFontAsset = 'assets/fonts/NotoSansTC-Regular-subset.ttf';

/// 備用字型（日文漢字等台灣字型沒有的字）的 asset 路徑
const String pdfFallbackFontAsset =
    'assets/fonts/NotoSansJP-Regular-fallback.ttf';

/// 分享用的檔名（不含副檔名）：拿掉字型沒有的符號與檔名不能用的字元，空了用「行程」
String pdfFileName(String title) {
  final name = pdfSafeText(title)
      .replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return name.isEmpty ? '行程' : name;
}

/// [text] 去掉字型沒有的符號之後的樣子
String pdfSafeText(String text) =>
    text.replaceAll(_unsupported, '').replaceAll(RegExp(r'[ \t]+\n'), '\n');

/// 把匯出的純文字排成 PDF：第一行是標題，沒有縮排也沒有「・」開頭的行是小標題
/// （某一天、航班等區塊），「・」與縮排的行是項目；網址可以點。
///
/// [fontBytes] 是要嵌入的 TrueType 字型（中日文字要用有字形的字型，見 `assets/fonts/`）；
/// [fallbackFontBytes] 是主字型缺字時改用的字型（日文漢字）。
Future<Uint8List> buildExportPdf({
  required String text,
  required Uint8List fontBytes,
  Uint8List? fallbackFontBytes,
  String? title,
}) async {
  final font = pw.Font.ttf(ByteData.sublistView(fontBytes));
  final fallback = fallbackFontBytes == null
      ? null
      : pw.Font.ttf(ByteData.sublistView(fallbackFontBytes));
  final theme = pw.ThemeData.withFont(
    base: font,
    bold: font,
    italic: font,
    boldItalic: font,
    fontFallback: fallback == null ? const [] : [fallback],
  );
  final lines = text.split('\n');
  const body = 10.5;
  const accent = PdfColor.fromInt(0xFF1F5FA8);

  pw.Widget spans(String line, {double size = body, PdfColor? color}) {
    final children = <pw.InlineSpan>[];
    var last = 0;
    for (final m in _url.allMatches(line)) {
      if (m.start > last) {
        children.add(pw.TextSpan(text: line.substring(last, m.start)));
      }
      children.add(
        pw.TextSpan(
          text: m.group(0),
          annotation: pw.AnnotationUrl(m.group(0)!),
          style: const pw.TextStyle(
            color: accent,
            decoration: pw.TextDecoration.underline,
          ),
        ),
      );
      last = m.end;
    }
    if (last < line.length) {
      children.add(pw.TextSpan(text: line.substring(last)));
    }
    return pw.RichText(
      text: pw.TextSpan(
        style: pw.TextStyle(fontSize: size, color: color, lineSpacing: 2),
        children: children,
      ),
    );
  }

  final widgets = <pw.Widget>[];
  var first = true;
  for (final raw in lines) {
    final line = pdfSafeText(raw);
    if (line.trim().isEmpty) {
      widgets.add(pw.SizedBox(height: 6));
      continue;
    }
    if (first) {
      first = false;
      widgets.add(spans(line.trim(), size: 20, color: accent));
      widgets.add(pw.SizedBox(height: 6));
      continue;
    }
    final indent = raw.length - raw.trimLeft().length;
    if (indent == 0 && !raw.startsWith('・')) {
      widgets
        ..add(pw.SizedBox(height: 4))
        ..add(spans(line.trim(), size: 14, color: accent))
        ..add(pw.Divider(thickness: 0.5, color: PdfColors.grey500, height: 6));
      continue;
    }
    widgets.add(
      pw.Padding(
        padding: pw.EdgeInsets.only(left: indent * 7.0, bottom: 1.5),
        child: spans(line.trimLeft()),
      ),
    );
  }

  final doc = pw.Document(title: title, creator: 'Vault Trip');
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 40, 40, 44),
        theme: theme,
      ),
      footer: (ctx) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${ctx.pageNumber} / ${ctx.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
        ),
      ),
      build: (_) => widgets,
    ),
  );
  return doc.save();
}

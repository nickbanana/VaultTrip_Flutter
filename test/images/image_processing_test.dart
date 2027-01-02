import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:vault_trip/services/images/image_processing.dart';

void main() {
  /// 解碼與編碼要用真實時間跑
  Future<Uint8List> process(WidgetTester tester, Uint8List source) async =>
      (await tester.runAsync(() => processImage(source)))!;

  void expectColor(img.Pixel p, int r, int g, int b) {
    expect(p.r, closeTo(r, 10));
    expect(p.g, closeTo(g, 10));
    expect(p.b, closeTo(b, 10));
  }

  Uint8List jpeg(int width, int height) =>
      img.encodeJpg(img.Image(width: width, height: height));

  testWidgets('直拍照片轉正，而且不帶 EXIF（含 GPS）', (tester) async {
    final photo = img.Image(width: 400, height: 200);
    img.fill(photo, color: img.ColorRgb8(255, 0, 0));
    img.fillRect(
      photo,
      x1: 0,
      y1: 0,
      x2: 199,
      y2: 199,
      color: img.ColorRgb8(0, 0, 255),
    );
    // 6：要順時針轉 90 度才是正的，左半邊會到上方
    photo.exif.imageIfd.orientation = 6;
    photo.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
    final source = img.encodeJpg(photo);
    expect(String.fromCharCodes(source), contains('Exif'));

    final output = await process(tester, source);

    expect(String.fromCharCodes(output), isNot(contains('Exif')));
    final result = img.decodeJpg(output)!;
    expect((result.width, result.height), (200, 400));
    expectColor(result.getPixel(100, 50), 0, 0, 255);
    expectColor(result.getPixel(100, 350), 255, 0, 0);
  });

  for (final (from, to) in [
    ((3200, 2400), (1600, 1200)),
    ((1200, 2400), (800, 1600)),
    ((800, 600), (800, 600)),
    ((4000, 1), (1600, 1)),
  ]) {
    testWidgets('尺寸：$from → $to', (tester) async {
      final output = await process(tester, jpeg(from.$1, from.$2));
      final result = img.decodeJpg(output)!;
      expect((result.width, result.height), to);
    });
  }

  testWidgets('透明背景補白色', (tester) async {
    final output = await process(
      tester,
      img.encodePng(img.Image(width: 20, height: 20, numChannels: 4)),
    );
    final p = img.decodeJpg(output)!.getPixel(10, 10);
    expect([p.r, p.g, p.b], everyElement(greaterThanOrEqualTo(250)));
  });

  testWidgets('不是圖片就丟例外', (tester) async {
    Object? error;
    await tester.runAsync(() async {
      try {
        await processImage(Uint8List.fromList([1, 2, 3]));
      } catch (e) {
        error = e;
      }
    });
    expect(error, isNotNull);
  });
}

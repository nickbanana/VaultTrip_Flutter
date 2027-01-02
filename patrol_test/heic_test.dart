import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:patrol/patrol.dart';
import 'package:vault_trip/services/images/image_processing.dart';

import 'heic_sample.dart';

void main() {
  // 流程 3：HEIC 照片轉成要存的 JPEG。
  // 驗證：HEIC 靠 Android 解碼，電腦上的測試讀不了，只能在裝置上測。
  patrolTest('HEIC 照片會轉正、去掉拍攝位置，存成 JPEG', ($) async {
    final jpeg = await processImage(heicSample);

    final decoded = img.decodeJpg(jpeg)!;
    expect((decoded.width, decoded.height), (120, 200));
    final top = decoded.getPixel(60, 30);
    final bottom = decoded.getPixel(60, 170);
    expect(top.r, greaterThan(150), reason: '上半應該是紅的');
    expect(top.b, lessThan(100), reason: '上半應該是紅的');
    expect(bottom.b, greaterThan(150), reason: '下半應該是藍的');
    expect(bottom.r, lessThan(100), reason: '下半應該是藍的');
    expect(decoded.exif.isEmpty, isTrue, reason: '不能留下拍攝位置');
  });
}

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:vault_trip/utils/background.dart';

/// 存進旅途資料夾的圖片，長邊最多這麼多像素
const int maxImageSide = 1600;

const int _jpegQuality = 85;

typedef _Pixels = ({int width, int height, ByteData rgba});

/// 把選到的圖片轉成要存的 JPEG：轉正、縮小（不放大）、透明補白底。
/// 只拿畫面重新編碼，所以原檔的 EXIF（拍攝位置等）不會留下。讀不出來時丟例外。
Future<Uint8List> processImage(Uint8List source) async =>
    runInBackground(_encode, await _decode(source));

Future<_Pixels> _decode(Uint8List source) async {
  // 解碼時會套用 EXIF 的方向，這裡拿到的長寬是轉正後的
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(source),
    getTargetSize: (width, height) {
      final scale = math.min(1.0, maxImageSide / math.max(width, height));
      return ui.TargetImageSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    },
  );
  ui.Image? decoded;
  ui.Picture? picture;
  ui.Image? flat;
  try {
    decoded = (await codec.getNextFrame()).image;
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src)
      ..drawImage(decoded, ui.Offset.zero, ui.Paint());
    picture = recorder.endRecording();
    flat = await picture.toImage(decoded.width, decoded.height);
    final rgba = await flat.toByteData();
    if (rgba == null) throw StateError('讀不到圖片的像素');
    return (width: flat.width, height: flat.height, rgba: rgba);
  } finally {
    flat?.dispose();
    picture?.dispose();
    decoded?.dispose();
    codec.dispose();
  }
}

Uint8List _encode(_Pixels pixels) => img.encodeJpg(
  img.Image.fromBytes(
    width: pixels.width,
    height: pixels.height,
    bytes: pixels.rgba.buffer,
    numChannels: 4,
  ),
  quality: _jpegQuality,
);

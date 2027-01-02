import 'dart:math';
import 'dart:ui' as ui;

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// 畫編號標記的圖（圓形或膠囊形，中間是 `2`、`1·4`），畫過的留著重用。
/// 畫圖是非同步的，畫好之前呼叫端先用預設標記。
class NumberedMarkerCache {
  final double pixelRatio;
  final Map<Object, Future<BitmapDescriptor>> _icons = {};

  NumberedMarkerCache({required this.pixelRatio});

  Future<BitmapDescriptor> of(
    String label, {
    required Color fill,
    required Color text,
    required bool selected,
  }) => _icons.putIfAbsent((
    label,
    fill,
    text,
    selected,
  ), () => _draw(label, fill: fill, text: text, selected: selected));

  /// 飯店：和編號標記一樣大，中間是床的圖示
  Future<BitmapDescriptor> hotel({required Color fill, required Color text}) =>
      _icons.putIfAbsent(
        ('hotel', fill, text),
        () => _draw(
          String.fromCharCode(Icons.hotel.codePoint),
          fill: fill,
          text: text,
          selected: false,
          icon: Icons.hotel,
        ),
      );

  /// 圓點：紅點與它往下一站的亮點。[corner] 時畫在圖的右上角、中間留透明，
  /// 疊在編號標記上才看得到編號。
  Future<BitmapDescriptor> dot({
    required Color fill,
    required Color border,
    required double diameter,
    bool corner = false,
  }) => _icons.putIfAbsent(
    ('dot', fill, border, diameter, corner),
    () => _toImage(Size.square(corner ? diameter + 26 : diameter), (canvas) {
      final center = Offset(
        corner ? diameter / 2 + 26 : diameter / 2,
        diameter / 2,
      );
      canvas
        ..drawCircle(center, diameter / 2, Paint()..color = border)
        ..drawCircle(center, diameter / 2 - 2.5, Paint()..color = fill);
    }),
  );

  Future<BitmapDescriptor> _draw(
    String label, {
    required Color fill,
    required Color text,
    required bool selected,
    IconData? icon,
  }) async {
    final height = selected ? 38.0 : 28.0;
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: text,
          fontSize: icon != null ? 18 : (selected ? 18 : 14),
          fontWeight: icon == null ? FontWeight.w700 : null,
          fontFamily: icon?.fontFamily,
          package: icon?.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = icon != null ? height : max(height, painter.width + 16);
    final size = Size(width, height);
    final image = await _toImage(size, (canvas) {
      final shape = RRect.fromRectAndRadius(
        (Offset.zero & size).deflate(1.5),
        Radius.circular(height / 2),
      );
      canvas
        ..drawRRect(shape, Paint()..color = fill)
        ..drawRRect(
          shape,
          Paint()
            ..color = text
            ..style = PaintingStyle.stroke
            ..strokeWidth = selected ? 3 : 2,
        );
      painter.paint(
        canvas,
        Offset((width - painter.width) / 2, (height - painter.height) / 2),
      );
    });
    painter.dispose();
    return image;
  }

  Future<BitmapDescriptor> _toImage(
    Size size,
    void Function(Canvas canvas) paint,
  ) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(pixelRatio));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      (size.width * pixelRatio).ceil(),
      (size.height * pixelRatio).ceil(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    return BitmapDescriptor.bytes(
      data!.buffer.asUint8List(),
      imagePixelRatio: pixelRatio,
    );
  }
}

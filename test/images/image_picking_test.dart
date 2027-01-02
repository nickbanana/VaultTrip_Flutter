import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:vault_trip/providers/image_picking_provider.dart';

void main() {
  test('Android 一律用相片選擇器，不是檔案選擇器', () {
    final original = ImagePickerPlatform.instance;
    addTearDown(() => ImagePickerPlatform.instance = original);
    final android = ImagePickerAndroid();
    ImagePickerPlatform.instance = android;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(imagePickingProvider);
    expect(android.useAndroidPhotoPicker, isTrue);
  });
}

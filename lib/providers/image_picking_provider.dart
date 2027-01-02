import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:vault_trip/services/images/image_processing.dart';

/// 從相簿選（可多選）或拍一張；取消是空清單。測試用假的取代。
typedef ImagePicking = Future<List<XFile>> Function({required bool camera});

final imagePickingProvider = Provider<ImagePicking>((ref) {
  // 預設只有 Android 16 以上用相片選擇器，較舊的會開檔案選擇器
  final platform = ImagePickerPlatform.instance;
  if (platform is ImagePickerAndroid) platform.useAndroidPhotoPicker = true;
  final picker = ImagePicker();
  return ({required camera}) async => camera
      ? [?await picker.pickImage(source: ImageSource.camera)]
      : await picker.pickMultiImage();
});

/// 把選到的圖片轉成要存的內容，見 [processImage]
final imageProcessingProvider =
    Provider<Future<Uint8List> Function(Uint8List source)>(
      (ref) => processImage,
    );

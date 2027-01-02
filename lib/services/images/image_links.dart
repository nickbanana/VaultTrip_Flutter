final RegExp _imageExtension = RegExp(
  r'\.(?:jpe?g|png|webp|gif|bmp|heic)$',
  caseSensitive: false,
);

/// [path] 的副檔名是能顯示的圖片
bool isImagePath(String path) => _imageExtension.hasMatch(path);

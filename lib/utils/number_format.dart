/// 在整數部分加上千分位符，例如 `12000` → `12,000`、`-1234.5` → `-1,234.5`。
/// 不是純數字的文字（空白、`約 3000` 等）原樣回傳。
String formatThousands(String text) {
  final match = RegExp(r'^(-?)(\d+)(\.\d+)?$').firstMatch(text.trim());
  if (match == null) return text;
  final digits = match.group(2)!;
  final grouped = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+$)'),
    (_) => ',',
  );
  return '${match.group(1)}$grouped${match.group(3) ?? ''}';
}

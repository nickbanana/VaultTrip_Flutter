import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 現在時間（手機的日期與時區）；測試換成固定的時間
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

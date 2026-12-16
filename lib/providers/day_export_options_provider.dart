import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/services/export/export_options.dart';

const String _key = 'day_export_options';

/// 單日匯出的選項；記住上次的選擇（沒有就是「給家人」的預設）
class DayExportOptionsNotifier extends Notifier<DayExportOptions> {
  bool _touched = false;

  @override
  DayExportOptions build() {
    _load();
    return DayExportOptions.family;
  }

  Future<void> _load() async {
    try {
      final raw = await SharedPreferencesAsync().getString(_key);
      if (raw == null || _touched) return;
      final json = jsonDecode(raw);
      if (json is Map<String, dynamic>) {
        state = DayExportOptions.fromJson(json);
      }
    } catch (e) {
      debugPrint('讀取匯出選項失敗：$e');
    }
  }

  Future<void> update(DayExportOptions options) async {
    _touched = true;
    state = options;
    try {
      await SharedPreferencesAsync().setString(
        _key,
        jsonEncode(options.toJson()),
      );
    } catch (e) {
      debugPrint('儲存匯出選項失敗：$e');
    }
  }

  /// 還原成「給家人」的預設
  Future<void> reset() => update(DayExportOptions.family);
}

final dayExportOptionsProvider =
    NotifierProvider<DayExportOptionsNotifier, DayExportOptions>(
      DayExportOptionsNotifier.new,
    );

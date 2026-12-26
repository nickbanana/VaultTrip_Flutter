import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/services/itinerary/shopping_settlement.dart';

const String _key = 'shopping_settlement_fees';

/// 代購結算的手續費；記住上次填的
class SettlementFeesNotifier extends AsyncNotifier<SettlementFees> {
  @override
  Future<SettlementFees> build() async {
    try {
      final raw = await SharedPreferencesAsync().getString(_key);
      final json = raw == null ? null : jsonDecode(raw);
      if (json is Map<String, dynamic>) return SettlementFees.fromJson(json);
    } catch (e) {
      debugPrint('讀取手續費失敗：$e');
    }
    return const SettlementFees();
  }

  Future<void> save(SettlementFees fees) async {
    state = AsyncData(fees);
    try {
      await SharedPreferencesAsync().setString(_key, jsonEncode(fees.toJson()));
    } catch (e) {
      debugPrint('儲存手續費失敗：$e');
    }
  }
}

final settlementFeesProvider =
    AsyncNotifierProvider<SettlementFeesNotifier, SettlementFees>(
      SettlementFeesNotifier.new,
    );

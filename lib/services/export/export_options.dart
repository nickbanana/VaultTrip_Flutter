import 'package:flutter/foundation.dart';

/// 有方案（Plan A／Plan B）的那一天要輸出哪些方案
enum PlanExportMode {
  /// 只輸出已採用的方案；都還沒採用時列出全部（讀的人才知道還沒決定）
  adoptedOnly,

  /// 全部方案，已採用的標「已採用」
  all,
}

/// 引用的景點（`[[清單#別名|別名]]`）在輸出裡的樣子
enum PlaceExportStyle {
  /// 只留名稱
  nameOnly,

  /// 名稱，加上地址與地圖連結（有才寫）
  withDetails,
}

/// 單日純文字匯出的選項
@immutable
class DayExportOptions {
  /// 項目行首的時間（`09:00-10:30`）
  final bool includeTimes;

  /// 備案班次（子項目 `備案 時間 名稱`）
  final bool includeAlternatives;

  final PlanExportMode planMode;
  final PlaceExportStyle placeStyle;

  /// 當天其他區塊（航班、交通、住宿、備註）
  final bool includeSections;

  /// 住宿等區塊裡的訂房代碼、預約代碼；分享給別人前通常要關
  final bool includeBookingCodes;

  /// 花費行（`花費：1380 午餐`）
  final bool includeExpenses;

  /// 代購清單（單日：預計這天買的項目；整份行程：全部項目放在最後）。預設關
  final bool includeShopping;

  /// 代購清單裡的預算與實付（日幣單價）。預設關；委託人的收款金額分享前通常要關
  final bool includeShoppingPrices;

  const DayExportOptions({
    this.includeTimes = true,
    this.includeAlternatives = true,
    this.planMode = PlanExportMode.adoptedOnly,
    this.placeStyle = PlaceExportStyle.withDetails,
    this.includeSections = true,
    this.includeBookingCodes = false,
    this.includeExpenses = false,
    this.includeShopping = false,
    this.includeShoppingPrices = false,
  });

  /// 預設就是「給家人」：看得懂的景點資訊，不含訂房代碼與花費
  static const family = DayExportOptions();

  DayExportOptions copyWith({
    bool? includeTimes,
    bool? includeAlternatives,
    PlanExportMode? planMode,
    PlaceExportStyle? placeStyle,
    bool? includeSections,
    bool? includeBookingCodes,
    bool? includeExpenses,
    bool? includeShopping,
    bool? includeShoppingPrices,
  }) => DayExportOptions(
    includeTimes: includeTimes ?? this.includeTimes,
    includeAlternatives: includeAlternatives ?? this.includeAlternatives,
    planMode: planMode ?? this.planMode,
    placeStyle: placeStyle ?? this.placeStyle,
    includeSections: includeSections ?? this.includeSections,
    includeBookingCodes: includeBookingCodes ?? this.includeBookingCodes,
    includeExpenses: includeExpenses ?? this.includeExpenses,
    includeShopping: includeShopping ?? this.includeShopping,
    includeShoppingPrices: includeShoppingPrices ?? this.includeShoppingPrices,
  );

  Map<String, Object> toJson() => {
    'includeTimes': includeTimes,
    'includeAlternatives': includeAlternatives,
    'planMode': planMode.name,
    'placeStyle': placeStyle.name,
    'includeSections': includeSections,
    'includeBookingCodes': includeBookingCodes,
    'includeExpenses': includeExpenses,
    'includeShopping': includeShopping,
    'includeShoppingPrices': includeShoppingPrices,
  };

  /// 讀不懂的欄位退回預設值
  factory DayExportOptions.fromJson(Map<String, dynamic> json) {
    const d = DayExportOptions.family;
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    T pick<T extends Enum>(List<T> values, String key, T fallback) =>
        values.where((v) => v.name == json[key]).firstOrNull ?? fallback;
    return DayExportOptions(
      includeTimes: flag('includeTimes', d.includeTimes),
      includeAlternatives: flag('includeAlternatives', d.includeAlternatives),
      planMode: pick(PlanExportMode.values, 'planMode', d.planMode),
      placeStyle: pick(PlaceExportStyle.values, 'placeStyle', d.placeStyle),
      includeSections: flag('includeSections', d.includeSections),
      includeBookingCodes: flag('includeBookingCodes', d.includeBookingCodes),
      includeExpenses: flag('includeExpenses', d.includeExpenses),
      includeShopping: flag('includeShopping', d.includeShopping),
      includeShoppingPrices: flag(
        'includeShoppingPrices',
        d.includeShoppingPrices,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DayExportOptions && mapEquals(toJson(), other.toJson());

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 底部導覽「行程導覽」的位置
const int itineraryTab = 1;

/// 請主畫面切到某個分頁；每次都是新的物件，連續要求同一頁也算
class TabRequest {
  final int index;
  TabRequest(this.index);
}

class TabRequestNotifier extends Notifier<TabRequest?> {
  @override
  TabRequest? build() => null;

  void open(int index) => state = TabRequest(index);
}

final tabRequestProvider = NotifierProvider<TabRequestNotifier, TabRequest?>(
  TabRequestNotifier.new,
);

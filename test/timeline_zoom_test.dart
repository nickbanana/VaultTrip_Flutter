import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';

void main() {
  test('沒有帶入時預設「中」', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(timelineZoomProvider), defaultTimelineZoom);
    expect(timelineZoomLevels[defaultTimelineZoom].label(zhL10n), '中');
  });

  test('啟動時讀到的大小帶入為初始值；超出範圍退回預設', () {
    final large = ProviderContainer(
      overrides: [initialTimelineZoomProvider.overrideWithValue(2)],
    );
    addTearDown(large.dispose);
    expect(large.read(timelineZoomProvider), 2);

    final bad = ProviderContainer(
      overrides: [initialTimelineZoomProvider.overrideWithValue(9)],
    );
    addTearDown(bad.dispose);
    expect(bad.read(timelineZoomProvider), defaultTimelineZoom);
  });

  test('select 更新目前的大小，超出範圍退回預設', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(timelineZoomProvider.notifier).select(0);
    expect(container.read(timelineZoomProvider), 0);
    await container.read(timelineZoomProvider.notifier).select(-1);
    expect(container.read(timelineZoomProvider), defaultTimelineZoom);
  });
}

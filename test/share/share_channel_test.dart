import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/main.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/share/share_channel.dart';
import 'package:vault_trip/views/share/share_import_screen.dart';

import '../support/fakes.dart';

const _channel = MethodChannel('vault_trip/share');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;

  /// 原生端暫存的分享文字（取走即清除）
  String? pending;

  /// 原生端暫存的連結（取走即清除）
  String? pendingLink;

  void mockNative() {
    pending = null;
    pendingLink = null;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      if (call.method == 'takeLink') {
        final link = pendingLink;
        pendingLink = null;
        return link;
      }
      if (call.method != 'takeSharedText') return null;
      final text = pending;
      pending = null;
      return text;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  /// 模擬原生端通知有新的分享
  Future<void> notify([String method = 'sharedTextAvailable']) async {
    await messenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(MethodCall(method)),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
  }

  test('啟動時已有文字收到一次，之後的通知取走新文字', () async {
    mockNative();
    pending = '第一個';
    final received = <String>[];
    await ShareChannel().listen(received.add);
    expect(received, ['第一個']);

    pending = '第二個';
    await notify();
    expect(received, ['第一個', '第二個']);
  });

  test('啟動時取走連結，不當成分享的文字', () async {
    mockNative();
    pendingLink = 'https://nickbanana.github.io/trip#index';
    final texts = <String>[];
    final links = <Uri>[];
    await ShareChannel().listen(texts.add, onLink: links.add);
    expect(links.single.fragment, 'index');
    expect(texts, isEmpty);
  });

  test('收到連結通知再取一次，不影響分享', () async {
    mockNative();
    final texts = <String>[];
    final links = <Uri>[];
    await ShareChannel().listen(texts.add, onLink: links.add);
    pendingLink = 'https://nickbanana.github.io/trip#day=2027-02-20';
    await notify('linkAvailable');
    expect(links.single.fragment, 'day=2027-02-20');
    expect(texts, isEmpty);

    pending = '文字';
    await notify();
    expect(texts, ['文字']);
    expect(links, hasLength(1));
  });

  test('不是網址的連結忽略', () async {
    mockNative();
    pendingLink = 'https://[壞掉';
    final links = <Uri>[];
    await ShareChannel().listen((_) {}, onLink: links.add);
    expect(links, isEmpty);
  });

  test('null 或空白不呼叫', () async {
    mockNative();
    final received = <String>[];
    await ShareChannel().listen(received.add);
    pending = '  ';
    await notify();
    expect(received, isEmpty);
  });

  test('channel 沒有實作（桌面）不丟例外', () async {
    await ShareChannel().listen((_) {});
  });

  testWidgets('連續分享疊出兩個匯入畫面', (tester) async {
    mockNative();
    pending = 'https://example.com/1';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith(() => FakeSettings())],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ShareImportScreen), findsOneWidget);

    pending = 'https://example.com/2';
    await tester.runAsync(notify);
    await tester.pumpAndSettle();
    expect(
      find.byType(ShareImportScreen, skipOffstage: false),
      findsNWidgets(2),
    );
  });
}

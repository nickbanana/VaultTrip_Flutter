import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/share/short_link_resolver.dart';

final _short = Uri.parse('https://maps.app.goo.gl/x');
const _long = 'https://www.google.com/maps/place/a/data=!3d1!4d2';

void main() {
  late List<String> requested;

  RedirectFetcher fake(Map<String, String> redirects) {
    requested = [];
    return (url) async {
      requested.add(url.toString());
      return redirects[url.toString()];
    };
  }

  test('短連結轉一次得到長網址', () async {
    final fetch = fake({_short.toString(): _long});
    expect((await resolveMapsUrl(_short, fetch: fetch)).toString(), _long);
    expect(requested, [_short.toString()]);
  });

  test('已經是長網址不發請求', () async {
    final url = Uri.parse(_long);
    expect(await resolveMapsUrl(url, fetch: fake({})), url);
    expect(requested, isEmpty);
  });

  test('相對的 Location 以目前網址解析', () async {
    final start = Uri.parse('https://www.google.com/x');
    final fetch = fake({start.toString(): '/maps/place/a'});
    expect(
      (await resolveMapsUrl(start, fetch: fetch)).toString(),
      'https://www.google.com/maps/place/a',
    );
  });

  test('轉到 http 或非 Google 網域：null，且不對它發請求', () async {
    for (final target in [
      'http://www.google.com/maps/place/a',
      'https://google.com.evil.example/maps/place/a',
    ]) {
      final fetch = fake({_short.toString(): target});
      expect(await resolveMapsUrl(_short, fetch: fetch), isNull);
      expect(requested, [_short.toString()]);
    }
  });

  test('短連結之後停在沒有 /maps/ 的 Google 網址：回傳它', () async {
    const target = 'https://www.google.com/maps?q=Name,+Address&ftid=0x1';
    final fetch = fake({_short.toString(): target});
    expect((await resolveMapsUrl(_short, fetch: fetch)).toString(), target);
  });

  test('超過 5 次：null', () async {
    final fetch = fake({_short.toString(): _short.toString()});
    expect(await resolveMapsUrl(_short, fetch: fetch), isNull);
    expect(requested, hasLength(5));
  });

  test('丟例外、逾時、沒有轉址：null', () async {
    expect(
      await resolveMapsUrl(_short, fetch: (_) async => throw Exception('x')),
      isNull,
    );
    expect(
      await resolveMapsUrl(
        _short,
        fetch: (_) => Completer<String?>().future,
        timeout: const Duration(milliseconds: 20),
      ),
      isNull,
    );
    expect(await resolveMapsUrl(_short, fetch: (_) async => null), isNull);
  });
}

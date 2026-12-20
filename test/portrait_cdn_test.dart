import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/app_shared.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

void main() {
  test('portrait preview and thumbnails use the original R2 asset', () {
    const url = 'https://image.jmsht.one/real/anime-nobg-test.webp';
    for (final width in [420, 800, 1280]) {
      final preview = CdnUtil.resize(url, width: width);
      final provider = NovelPortraitCache.instance.get(preview) as NetworkImage;
      expect(provider.url, url);
    }
  });

  test('signed and non-CDN URLs stay intact', () {
    for (final url in [
      'https://image.jmsht.one/real/test.webp?signature=abc',
      'https://v3.fal.media/example.jpg',
      'assets/images/default.png',
    ]) {
      expect(CdnUtil.resize(url), url);
    }
  });
}

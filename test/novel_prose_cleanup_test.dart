import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';

void main() {
  test('prose removes separator lines and decorative dialogue prefixes', () {
    expect(novelTextWithoutSymbolOnlyLines('--\n-- 你终于来了。\n他停了下来。 ---\n***'),
        '你终于来了。\n他停了下来。');
  });
  test('inline ASCII dashes become prose punctuation without losing words', () {
    expect(novelTextWithoutSymbolOnlyLines('他停下 -- 门后有人。\n“等--等等！”'),
        '他停下，门后有人。\n“等，等等！”');
  });
  test('contact dialogue normalizes Chinese em dashes', () {
    expect(novelTextWithoutSymbolOnlyLines('联络人那栏，明天中午之前补上——学校一开门就去办，别再拖。'),
        '联络人那栏，明天中午之前补上，学校一开门就去办，别再拖。');
  });
  test('normal punctuation, negative values and single hyphens survive', () {
    const text='“别动，听我说。”\n气温 -5°C，HP-10，COVID-19。';
    expect(novelTextWithoutSymbolOnlyLines(text), text);
  });
  test('literal newlines in restored text use the same cleanup', () {
    expect(novelTextWithoutSymbolOnlyLines(r'--第一段。\n---\n第二段--但是门锁住了。'),
        '第一段。\n第二段，但是门锁住了。');
  });
}

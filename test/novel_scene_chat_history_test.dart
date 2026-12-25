import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_chat_history.dart';
import 'package:youran_ai/features/novel/novel_scene_bubble_paging.dart';

void main() {
  test('direct speech keeps the recipient even when silent', () {
    final history = NovelSceneChatHistory(nowMilliseconds: () => 60000);
    history.ingest({'at': 1, 'replies': [
      {'id': '42', 'name': '苏晴', 'text': '还疼吗？', 'addressed_to': '43', 'addressed_name': '何澄'},
      {'id': '44', 'name': '郑雯', 'text': '来帮忙', 'addressed_to': 'player'},
    ]});
    expect(history.value.map((e) => e.speaker), ['苏晴 → 何澄', '郑雯 → 你']);
    history.dispose();
  });
  testWidgets(
    'History waits for each speaker to finish and does not duplicate updates',
    (tester) async {
      final history = NovelSceneChatHistory(
        nowMilliseconds: () =>
            tester.binding.clock.now().millisecondsSinceEpoch,
      );
      final at = tester.binding.clock.now().millisecondsSinceEpoch;
      history.ingest({'at': at, 'player_text': '你好', 'awaiting_reply': true});
      final reply = {
        'at': at,
        'player_text': '你好',
        'replies': [
          {'id': 5, 'name': '廖志玲', 'text': '你好呀'},
        ],
      };
      history.ingest(reply);
      history.ingest(reply);
      expect(history.value, isEmpty);
      await tester.pump(const Duration(milliseconds: 1999));
      expect(history.value, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(history.value.map((e) => e.text), ['你好']);
      await tester.pump(const Duration(seconds: 6));
      expect(history.value.map((e) => e.text), ['你好', '你好呀']);
      history.ingest(reply);
      expect(history.value.length, 2);
      history.dispose();
    },
  );
  testWidgets('Long replies enter history only after their final page', (
    tester,
  ) async {
    final history = NovelSceneChatHistory(
      nowMilliseconds: () => tester.binding.clock.now().millisecondsSinceEpoch,
    );
    final text = List.filled(25, '这是很长的一句话。').join();
    final duration =
        novelSceneBubblePages(text).length * novelSceneBubblePageMilliseconds;
    history.ingest({
      'at': tester.binding.clock.now().millisecondsSinceEpoch,
      'replies': [
        {'id': 5, 'name': '廖志玲', 'text': text},
      ],
    });
    await tester.pump(Duration(milliseconds: duration - 1));
    expect(history.value, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(history.value.single.text, text);
    history.dispose();
  });
  testWidgets('Late replies use received time, not request time', (
    tester,
  ) async {
    final history = NovelSceneChatHistory(
      nowMilliseconds: () => tester.binding.clock.now().millisecondsSinceEpoch,
    );
    final at = tester.binding.clock.now().millisecondsSinceEpoch;
    history.ingest({'at': at, 'player_text': '你好', 'awaiting_reply': true});
    await tester.pump(const Duration(seconds: 9));
    history.ingest({
      'at': at,
      'received_at': at + 9000,
      'player_text': '你好',
      'replies': [
        {'id': 5, 'text': '我来了'},
      ],
    });
    expect(history.value.length, 1);
    await tester.pump(const Duration(seconds: 5));
    expect(history.value.length, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(history.value.length, 2);
    history.dispose();
  });
  testWidgets('Only twenty finished lines remain', (tester) async {
    final history = NovelSceneChatHistory(
      nowMilliseconds: () => tester.binding.clock.now().millisecondsSinceEpoch,
    );
    for (var i = 0; i < 30; i++) {
      history.ingest({
        'at': tester.binding.clock.now().millisecondsSinceEpoch,
        'player_text': '第$i句',
      });
      await tester.pump(const Duration(seconds: 6));
    }
    expect(history.value.length, 20);
    expect(history.value.first.text, '第10句');
    expect(history.value.last.text, '第29句');
    history.dispose();
  });
  testWidgets('Private flags survive; changing scene drops unfinished speech', (
    tester,
  ) async {
    var visible = true;
    final history = NovelSceneChatHistory(
      nowMilliseconds: () => tester.binding.clock.now().millisecondsSinceEpoch,
      canRecord: (_) => visible,
    );
    history.ingest({
      'at': tester.binding.clock.now().millisecondsSinceEpoch,
      'channel': 'private',
      'player_text': '悄悄说',
      'replies': [
        {'id': 5, 'text': '听到了'},
      ],
    });
    await tester.pump(const Duration(seconds: 6));
    expect(history.value.single.isPrivate, isTrue);
    visible = false;
    await tester.pump(const Duration(seconds: 6));
    expect(history.value.length, 1);
    history.dispose();
  });
  testWidgets('Relay history keeps the request private and NPC speech public', (tester) async {
    final history=NovelSceneChatHistory(nowMilliseconds:()=>tester.binding.clock.now().millisecondsSinceEpoch);
    history.ingest({'at':tester.binding.clock.now().millisecondsSinceEpoch,'channel':'private',
      'player_text':'帮我问问','replies':[{'id':5,'name':'廖志玲','text':'能先付押金吗？','channel':'nearby'},
      {'id':6,'name':'中村','text':'需要区内住户作保。','channel':'nearby'}]});
    await tester.pump(const Duration(seconds:6));
    expect(history.value.single.isPrivate,isTrue);
    await tester.pump(const Duration(seconds:6));
    expect(history.value.last.speaker,'廖志玲');
    expect(history.value.last.isPrivate,isFalse);
    await tester.pump(const Duration(seconds:6));
    expect(history.value.last.speaker,'中村');
    expect(history.value.last.isPrivate,isFalse);
    history.dispose();
  });

}

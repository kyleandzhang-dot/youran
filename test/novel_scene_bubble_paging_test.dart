import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_scene_bubble_paging.dart';
void main() {
  test('only the active speaker and listener face one another', () {
    final d = <String,dynamic>{'at':0,'player_text':'你好','target_id':'a','replies':[
      {'id':'a','name':'甲','addressed_to':'player','text':'好。'},
      {'id':'b','name':'乙','addressed_to':'a','text':'走吧。'},
      {'id':'a','name':'甲','text':'大家好。'},
    ]};
    const names = {'a':'甲','b':'乙'};
    NovelSceneBubblePlayback turn(int ms) => novelSceneBubblePlayback(d,null,ms)!;
    expect(turn(100).label(names),'对甲说');
    expect(turn(2100).label(names),'对你说');
    expect(turn(2100).partnerOf('b'),isNull);
    expect(turn(8100).label(names),'对甲说');
    expect(turn(8100).partnerOf('b'),'a');
    expect(turn(8100).partnerOf('a'),'b');
    expect(turn(8100).partnerOf('player'),isNull);
    expect(turn(14100).label(names),'');
    expect(turn(14100).partnerOf('a'),isNull);
    expect(novelSceneBubblePlayback(d,null,20000),isNull);
  });

  test('actions wait for their own final page including private replies', () {
    final text = List.filled(40,'你慢点走。').join();
    final d = <String,dynamic>{'scene_id':'reef','at':1000,'received_at':5500,
      'player_text':'走吧','replies':[
        {'id':'1','text':text,'channel':'private'},
        {'id':'2','text':'好。'},
        {'id':'3','text':'','movement':{'x':.4}},
      ]};
    final end = novelSceneActionTimes(d);
    expect(end['1'],5500+novelSceneBubblePages(text,private:true).length*novelSceneBubblePageMilliseconds);
    expect(end['2'],1000+novelSceneDialogueDuration(d));
    expect(end['1'],lessThan(end['2']!));
    expect(end.containsKey('3'),isFalse);
  });
  test('An exchange owns speech while awaiting and throughout a long reply', () {
    final d=<String,dynamic>{'scene_id':'reef','at':1000,'awaiting_reply':true,'player_text':'你好'};
    expect(novelSceneConversationActive(d,40000,sceneId:'reef'),isTrue);
    d['awaiting_reply']=false;d['received_at']=40000;
    d['replies']=[{'id':'2','text':List.filled(40,'还有很多话要说。').join()}];
    expect(novelSceneConversationActive(d,45000,sceneId:'reef'),isTrue);
    final end=1000+novelSceneDialogueDuration(d);
    expect(novelSceneConversationActive(d,end,sceneId:'reef'),isFalse);
    expect(novelSceneConversationActive(d,45000,sceneId:'other'),isFalse);
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Each page keeps the current speaker, including private replies and returning speakers', () {
    final dialogue = <String, dynamic>{
      'at': 0, 'player_text': '再说一遍', 'channel': 'nearby',
      'replies': [
        {'id': '38', 'name': '石奎', 'text': '早市'},
        {'id': '40', 'name': '谷九', 'text': '等一下', 'channel': 'private'},
        {'id': '38', 'name': '石奎', 'text': '午前'},
      ],
    };
    const start = novelScenePlayerBubbleMilliseconds;
    const page = novelSceneBubblePageMilliseconds;
    expect(novelSceneBubblePlayback(dialogue, 'player-dialogue', 50)?.speakerName, '你');
    expect(novelSceneBubblePlayback(dialogue, '38', start)?.speakerName, '石奎');
    expect(novelSceneBubblePlayback(dialogue, '38', start + page), isNull);
    final aside = novelSceneBubblePlayback(dialogue, '40', start + page)!;
    expect(aside.speakerName, '谷九');
    expect(aside.isPrivate, isTrue);
    final last = novelSceneBubblePlayback(dialogue, '38', start + 2 * page)!;
    expect(last.speakerName, '石奎');
    expect(last.text, '午前');
  });
  test('Four nearby speakers take turns after the player finishes', () {
    final dialogue = <String, dynamic>{
      'at': 0, 'player_text': '大家觉得电影好看吗？', 'received_at': 3000,
      'replies': [for (var i = 1; i <= 4; i++) {'id': '$i', 'text': '回答$i'}],
    };
    for (var i = 1; i <= 4; i++) {
      final now = 3000 + (i - 1) * novelSceneBubblePageMilliseconds;
      for (var id = 1; id <= 4; id++) {
        final bubble = novelSceneBubblePlayback(dialogue, '$id', now);
        expect(bubble?.text, id == i ? '回答$i' : null);
      }
    }
    expect(novelSceneConversationActive(dialogue, 27000), isFalse);
  });
  test('Long Chinese replies preserve every character and fit three lines', () {
    final text = List.filled(20, '我记得那天你在海边救了我，我们一起走向灯塔。').join();
    for (final private in [false, true]) {
      final pages = novelSceneBubblePages(text, private: private);
      expect(pages.length, greaterThan(1));
      expect(pages.join(), text);
      for (final page in pages) {
        final p = TextPainter(text: TextSpan(text: page, style: TextStyle(
          fontSize: private ? 13 : 12, height: 1.3, fontWeight: FontWeight.w600)),
          textDirection: TextDirection.ltr, maxLines: 3)..layout(maxWidth: private ? 150 : 136);
        expect(p.didExceedMaxLines, false);
        p.dispose();
      }
    }
  });
  test('Emoji are removed while explicit newlines survive paging', () {
    const text = '你好👨‍👩‍👧‍👦！\n我们走吧🌧️。\n第二句话。\n第三句话。\n第四句话。';
    expect(novelSceneBubblePages(text).join(), '你好！\n我们走吧。\n第二句话。\n第三句话。\n第四句话。');
  });
  test('Each page gets 6 seconds, with no old 35 second cutoff', () {
    final text=List.filled(100,'这是很长的回复。').join();
    final pages=novelSceneBubblePages(text).length;
    final duration=novelSceneDialogueDuration({'replies':[{'text':text}]});
    expect(duration,pages*6000);
    expect(duration,greaterThan(35000));
  });
  test('Bubble text contains no lock, clock, star or face emoji', () {
    expect(novelSceneBubblePages('🔒⏰⭐你好😊').join(),'你好');
  });
  test('Fast NPC reply waits until the player bubble finishes', () {
    final d=<String,dynamic>{'at':1000,'received_at':1500,'player_text':'你好',
      'replies':[{'id':'1','text':'你好呀'}]};
    expect(novelSceneBubblePlayback(d,'player-dialogue',2000)?.text,'你好');
    expect(novelSceneBubblePlayback(d,'1',2000),isNull);
    expect(novelSceneBubblePlayback(d,'player-dialogue',2999)?.text,'你好');
    expect(novelSceneBubblePlayback(d,'player-dialogue',3000),isNull);
    expect(novelSceneBubblePlayback(d,'1',3000)?.text,'你好呀');
    expect(novelSceneBubblePlayback(d,'1',7000)?.text,'你好呀');
    expect(novelSceneBubblePlayback(d,'1',9000),isNull);
  });
  test('Long private player messages share one two-second window', () {
    final text = List.filled(10, '你知道手机店在哪里吗？').join();
    final pages = novelSceneBubblePages(text, private: true);
    expect(pages.length, greaterThan(1));
    final d = <String,dynamic>{'at':0, 'player_text':text, 'channel':'private'};
    expect(novelSceneDialogueDuration(d), 2000);
    for (var i = 0; i < pages.length; i++) {
      final at = (2000 * (i + .8) / pages.length).round();
      final page = novelSceneBubblePlayback(d, 'player-dialogue', at)!;
      expect(novelSceneTypewriterText(page.text, page.typingAge!, player: true), pages[i]);
    }
    expect(novelSceneBubblePlayback(d,'player-dialogue',1999)?.text, pages.last);
    expect(novelSceneBubblePlayback(d,'player-dialogue',2000), isNull);
  });
  test('Late reply never restarts the player bubble', () {
    final d=<String,dynamic>{'at':1000,'received_at':8000,'player_text':'你好',
      'replies':[{'id':'1','text':'我来了'}]};
    expect(novelSceneBubblePlayback(d,'player-dialogue',8100),isNull);
    expect(novelSceneBubblePlayback(d,'1',7999),isNull);
    expect(novelSceneBubblePlayback(d,'1',8100)?.text,'我来了');
  });
  test('NPCs respond sequentially rather than talking over one another', () {
    final d=<String,dynamic>{'at':0,'player_text':'大家好','replies':[
      {'id':'1','text':'你好'},{'id':'2','text':'欢迎'}]};
    expect(novelSceneBubblePlayback(d,'1',6100)?.text,'你好');
    expect(novelSceneBubblePlayback(d,'2',6100),isNull);
    expect(novelSceneBubblePlayback(d,'1',12100),isNull);
    expect(novelSceneBubblePlayback(d,'2',12100)?.text,'欢迎');
    expect(novelSceneDialogueDuration(d),14000);
  });
  test('NPC typewriter reveals gradually and finishes before the page ends', () {
    const text='你好，我们慢慢聊一聊。';
    expect(novelSceneTypewriterText(text,0),'');
    final partial=novelSceneTypewriterText(text,.2);
    expect(partial.isNotEmpty,true);expect(partial.length,lessThan(text.length));
    expect(novelSceneTypewriterText(text,2.6),text);
  });
  test('Silent NPC pose commands still have an application window', () {
    expect(novelSceneDialogueDuration({'replies':[{'text':'','pose':'sit'}]}),6000);
  });
  test('A private player request can be followed by public NPC-to-NPC speech', () {
    final d=<String,dynamic>{'at':1000,'channel':'private','player_text':'你帮我问问中村',
      'replies':[{'id':'5','text':'可以先付押金吗？','channel':'nearby'},
                 {'id':'6','text':'还需要区内住户作保。','channel':'nearby'}]};
    expect(novelSceneBubblePlayback(d,'player-dialogue',2000)?.isPrivate,isTrue);
    expect(novelSceneBubblePlayback(d,'5',8000)?.isPrivate,isFalse);
    expect(novelSceneBubblePlayback(d,'6',8000),isNull);
    expect(novelSceneBubblePlayback(d,'6',10000)?.text,'还需要区内住户作保。');
  });

}

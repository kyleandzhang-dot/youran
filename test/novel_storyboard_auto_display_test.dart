import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_backend.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_socket_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_game_page.dart';
import 'package:youran_ai/features/novel/novel_image_provider.dart';
import 'package:youran_ai/features/novel/novel_widgets.dart';

class _Backend implements NovelBackend {
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Socket implements NovelSocketService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Bgm implements NovelBgmService {
  @override
  Future<void> dispose() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}


void main() {
  for (final panelCount in [4, 8]) {
  testWidgets('$panelCount-panel image shows while idle without a reader callback', (tester) async {
    final c=NovelGameController(scenarioId:'1',sessionId:'1',backend:_Backend(),
      socket:_Socket(),bgm:_Bgm(),settings:_Settings());
    c.messages=[const NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'scene')];
    c.sentences=const [NovelSentence(text:'First',storySourceStartSegment:0,storySourceEndSegment:0),
      NovelSentence(text:'Second',storySourceStartSegment:1,storySourceEndSegment:1)];
    await tester.pumpWidget(MaterialApp(home:novelStoryboardStageForTesting(c)));
    await tester.pump();
    expect(tester.binding.hasScheduledFrame,isFalse);
    final url='https://example.test/late-comic-$panelCount.png';
    final ready=Completer<ImageInfo>();
    final key=await NovelImageProvider.network(url).obtainKey(ImageConfiguration.empty);
    PaintingBinding.instance.imageCache.putIfAbsent(key,()=>OneFrameImageStreamCompleter(ready.future));
    c.messages=[NovelMessage(id:'10',role:NovelMessageRole.assistant,content:'scene',customAttributes:{
      'storyboard':{'ready':true,'sheets':[{'sheet_index':1,'image_url':url,'storyboard':{
        'panel_layout':panelCount == 8 ? 'grid_2x4' : 'grid_2x2','panel_count':panelCount,'shots':[
          for(var i=0;i<panelCount;i++){'shot_id':i+1,'panel_index':i,'reveal_after_segment':i}
        ]}}]}})];
    expect(c.isReaderPagePositionCurrent,isFalse);
    c.notifyListeners();
    expect(tester.binding.hasScheduledFrame,isTrue,reason:'a network event must schedule its own frame');
    await tester.pump();
    await tester.runAsync(() async {
      final recorder=ui.PictureRecorder();final canvas=Canvas(recorder);
      canvas.drawColor(Colors.blue,BlendMode.src);
      final image=await recorder.endRecording().toImage(2,panelCount ~/ 2);
      ready.complete(ImageInfo(image:image));
      await Future<void>.delayed(const Duration(milliseconds:10));
    });
    await tester.pump();await tester.pump();
    var background=tester.widget<NovelWorldBackground>(find.byType(NovelWorldBackground));
    expect(background.url,url);
    expect(background.storyboardPanelIndex,0,reason:'first crop must show before any swipe');
    expect(background.storyboardGridRows,panelCount ~/ 2);
    expect(c.isReaderPagePositionCurrent,isFalse);
    await tester.pump(const Duration(seconds:2));
    c.currentSentenceIndex=1;c.notifyListeners();
    expect(tester.binding.hasScheduledFrame,isTrue);
    await tester.pump();await tester.pump();
    background=tester.widget<NovelWorldBackground>(find.byType(NovelWorldBackground));
    expect(background.storyboardPanelIndex,1,reason:'cached-image crop change must rebuild independently');
    expect(c.isReaderPagePositionCurrent,isFalse);
    await tester.pumpWidget(const SizedBox());c.dispose();
    PaintingBinding.instance.imageCache.clear();PaintingBinding.instance.imageCache.clearLiveImages();
  });
  }
}

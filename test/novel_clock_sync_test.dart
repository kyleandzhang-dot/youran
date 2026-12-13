import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_clock_sync.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/http_novel_backend.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  NovelStoryClock clock(int day,int minute) => NovelStoryClock(dayIndex:day,minuteOfDay:minute,timePrecision:'clock');
  test('Historical third-day snapshot cannot replace the live fourth-day clock', () {
    final sync=NovelClockSync();
    expect(sync.accept(clock(3,1137),historical:true),isTrue);
    expect(sync.accept(clock(4,687)),isTrue);
    expect(sync.accept(clock(3,1137),historical:true),isFalse);
    expect(sync.accept(clock(4,692)),isTrue);
  });
  test('Late current responses and unknown-time snapshots cannot rewind the clock', () {
    final sync=NovelClockSync();
    expect(sync.accept(clock(4,687)),isTrue);
    expect(sync.accept(clock(4,680)),isFalse);
    expect(sync.accept(const NovelStoryClock(dayIndex:4)),isFalse);
    expect(sync.accept(clock(4,688)),isTrue);
  });
  test('Sleep and crossing midnight still advance normally', () {
    final sync=NovelClockSync();
    expect(sync.accept(clock(4,1300)),isTrue);
    expect(sync.accept(clock(5,280)),isTrue);
  });
  test('Explicit timeline reset accepts earlier time and rejects pre-revert requests', () {
    final sync=NovelClockSync();final before=sync.generation;
    sync.accept(clock(4,687));sync.reset();
    expect(sync.accept(clock(3,1137),historical:true),isTrue);
    expect(sync.accept(clock(4,700),requestGeneration:before),isFalse);
    expect(sync.accept(clock(3,1137),requestGeneration:sync.generation),isTrue);
  });
  test('Scene map always asks for its current clock without adding another request', () async {
    var calls=0;
    final backend=HttpNovelBackend(baseUrl:'https://example.test/api/v1',tokenProvider:()=>null,userIdProvider:()=>null,
      client:MockClient((request) async {
        calls++;
        expect(request.url.queryParameters['force_story_clock'],'true');
        return http.Response('{"data":{"story_clock":{"day_index":4,"minute_of_day":687}}}',200);
      }));
    final result=await backend.fetchSceneMap('1');
    expect(result['story_clock']['minute_of_day'],687);
    expect(calls,1);
    await backend.close();
  });
}

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/npc_laboratory.dart';

void main() {
  testWidgets('per-actor decisions, inspection, pause and manual steps', (
    tester,
  ) async {
    final calls = <Map>[];
    final slow = Completer<Map<String, dynamic>>();
    final widget = MaterialApp(
      home: NpcLaboratory(
        request: (body) async {
          calls.add(body);
          if (body['action'] == 'think') {
            if (body['actor'] == '4') return slow.future;
            return {
              'used_model': '4B',
              'decision': {'action': '等待', 'wait': 15},
            };
          }
          return {
            'version': 'v${calls.length}',
            'local_enabled': true,
            'local_models': ['4B', '2B', '0.8B'],
            'now': 480,
            'log': [],
            'people': [
              for (int i = 1; i <= 4; i++)
                {
                  'id': '$i',
                  'occupation': '职业',
                  'ready': body['action'] != 'advance',
                  'name': '角色$i',
                  'x': i,
                  'z': 8,
                  'bag': [
                    {
                      'name': '干粮',
                      'quantity': 2,
                      'consume_kind': 'eat',
                      'effects': {'satiety': 25},
                    },
                  ],
                  'memory': [
                    {'minute': 475, 'detail': '来到河边'},
                  ],
                  'goals': ['观察'],
                  'wallet': 5,
                  'action': '散步',
                  'satiety': 90,
                },
            ],
          };
        },
      ),
    );
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(widget);
    await tester.pump();
    await tester.tap(find.text('0.8B'));
    await tester.pump();
    expect(find.textContaining('Qwen3.5-0.8B'), findsOneWidget);
    await tester.tap(find.text('4B'));
    await tester.pump();
    expect(find.text('角色2'), findsOneWidget);
    await tester.tap(find.text('角色2'));
    await tester.pump();
    expect(find.text('身体状态'), findsOneWidget);
    await tester.tap(find.text('背包与账目'));
    await tester.pumpAndSettle();
    expect(find.text('干粮'), findsOneWidget);
    expect(find.text('× 2'), findsOneWidget);
    await tester.tap(find.text('记忆'));
    await tester.pumpAndSettle();
    expect(find.text('来到河边'), findsOneWidget);
    expect(calls.length, 1);
    await tester.tap(find.text('规则单步 +5 分'));
    await tester.pump();
    expect(calls.last, {'action': 'step', 'version': 'v1', 'actor': '2'});
    await tester.pump(const Duration(seconds: 5));
    await tester.binding.setSurfaceSize(const Size(844, 390));
    await tester.pump();
    await tester.tap(find.text('自动运行'));
    await tester.pump(const Duration(seconds: 4));
    expect(calls.where((e) => e['action'] == 'think').map((e) => e['actor']), [
      '1',
      '2',
      '3',
      '4',
    ]);
    expect(
      calls
          .where((e) => e['action'] == 'think')
          .every(
            (e) =>
                e['local'] == true &&
                e['local_model'] == '4B' &&
                !e.containsKey('vision'),
          ),
      isTrue,
    );
    expect(calls.last['action'], 'advance');
    expect(calls.last['decisions'].keys, ['1', '2', '3']);
    await tester.tap(find.text('2B'));
    await tester.pump();
    expect(find.text('自动运行'), findsOneWidget);
    expect(find.textContaining('Qwen3.5-2B'), findsOneWidget);
    final count = calls.length;
    slow.complete({
      'used_model': '4B',
      'decision': {'action': '散步'},
    });
    await tester.pump(const Duration(seconds: 9));
    expect(calls.length, count);
    await tester.tap(find.text('AI 单步'));
    await tester.pump();
    expect(calls.last['actor'], '2');
    expect(calls.last['action'], 'ai');
    expect(calls.last['local_model'], '2B');
    expect(calls.last.containsKey('personal'), isFalse);
  });

  testWidgets('one model failure does not stop other actors', (tester) async {
    final calls = <Map>[];
    await tester.pumpWidget(
      MaterialApp(
        home: NpcLaboratory(
          request: (body) async {
            calls.add(body);
            if (body['action'] == 'think') {
              if (body['actor'] == '1') throw StateError('unavailable');
              return {
                'used_model': '4B',
                'decision': {'action': '等待'},
              };
            }
            return {
              'local_enabled': true,
              'local_models': ['4B'],
              'now': 480,
              'log': [],
              'version': 'one',
              'people': [
                for (final id in ['1', '2'])
                  {
                    'id': id,
                    'name': '角色$id',
                    'occupation': '学生',
                    'goals': ['散步'],
                    'action': '等待',
                    'bag': [],
                    'ready': true,
                  },
              ],
            };
          },
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('自动运行'));
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('暂停'), findsOneWidget);
    expect(
      calls.where((e) => e['action'] == 'advance').single['decisions'].keys,
      ['2'],
    );
    expect(
      calls.where((e) => e['action'] == 'think' && e['actor'] == '1').length,
      1,
    );
    await tester.tap(find.text('暂停'));
  });

  testWidgets('cooldown starts after execution and speech has its own clock', (
    tester,
  ) async {
    final calls = <String>[];
    int revision = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NpcLaboratory(
          request: (body) async {
            if (body['action'] == 'think') {
              calls.add(body['actor']);
              return {
                'used_model': '4B',
                'decision': {'action': '交谈'},
              };
            }
            if (body['action'] == 'advance') revision++;
            return {
              'local_enabled': true,
              'local_models': ['4B'],
              'now': 480 + revision * 5,
              'revision': revision,
              'version': 'v$revision',
              'log': [],
              'people': [
                for (final id in ['1', '2'])
                  {
                    'id': id,
                    'name': '角色$id',
                    'occupation': '学生',
                    'goals': ['散步'],
                    'action': '等待',
                    'bag': [],
                    'ready': true,
                    'speech': revision == 1 && id == '1' ? '你好。' : '',
                  },
              ],
            };
          },
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('自动运行'));
    await tester.pump(const Duration(seconds: 3));
    expect(calls, ['1', '2']);
    await tester.pump(const Duration(milliseconds: 4999));
    expect(calls, ['1', '2']);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, ['1', '2', '2']);
    await tester.pump(const Duration(milliseconds: 1001));
    expect(calls, ['1', '2', '2', '1']);
    await tester.tap(find.text('暂停'));
    await tester.pump(const Duration(seconds: 12));
    expect(calls.length, 4);
  });
}

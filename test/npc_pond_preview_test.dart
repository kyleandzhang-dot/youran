import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/npc_lab_tile.dart';
import 'package:youran_ai/features/novel/npc_pond_preview.dart';

void main() {
  testWidgets('多人走动保持手选目标，午夜快进后全景显示首位出门角色', (tester) async {
    int phase = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: NpcPondPreview(
          request: (command) async {
            if (command['action'] == 'pond_skip') phase++;
            return {
              'revision': phase,
              'clock': '第2天 00:01',
              'people': [
                for (int i = 1; i <= 2; i++)
                  {
                    'id': '$i',
                    'name': '角色$i',
                    'job': '店员',
                    'status': '休息',
                    'vitals': {'stamina': 40, 'hydration': 50, 'satiety': 60},
                    'wake': phase == 0 || phase == 2 && i == 1
                        ? ''
                        : i == 1
                        ? '第2天 07:15'
                        : '第2天 07:30',
                  },
              ],
            };
          },
        ),
      ),
    );
    await tester.pump();
    NpcLabTile tile() => tester.widget<NpcLabTile>(find.byType(NpcLabTile));
    tile().onRange!('1,2');
    await tester.pump();
    await tester.tap(find.text('角色2'));
    await tester.pump();
    for (final ids in ['2,1', '1', '1,2', '1']) {
      tile().onRange!(ids);
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).decoration!.hintText,
        startsWith('对角色2说'),
      );
    }
    await tester.tap(find.text('下一时段'));
    await tester.pumpAndSettle();
    expect(find.textContaining('第2天 07:30'), findsOneWidget);
    await tester.tap(find.text('快进至 07:15'));
    await tester.pumpAndSettle();
    final payload = jsonDecode(tile().payload);
    expect(payload['focus'], '');
    expect(payload['people'].map((p) => p['id']), ['self', '1']);
    expect(find.textContaining('第2天 07:30'), findsOneWidget);
    await tester.tap(find.text('角色2'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).decoration!.hintText,
      startsWith('对角色1说'),
    );
  });
}

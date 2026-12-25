import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_stage_view.dart';

void main() {
  const size = Size(1000, 700);
  const left = Rect.fromLTWH(288, 325, 80, 145);
  const right = Rect.fromLTWH(614, 320, 76, 145);
  test('旁白全景 对答双人镜头 长句推近说话人', () {
    expect(stageShot(size, null, null, brief: false), Offset.zero & size);
    final pair = stageShot(size, left, right, brief: true);
    expect(stageShot(size, right, left, brief: true), pair);
    final single = stageShot(size, left, right, brief: false);
    expect(single.width, greaterThan(pair.width));
    expect(single.left, lessThanOrEqualTo(0));
    expect(single.right, greaterThanOrEqualTo(size.width));
  });
  testWidgets('头顶气泡跟随角色 打字不改变气泡位置 旁白不显示名字', (tester) async {
    final feed = StageScreen();
    addTearDown(feed.dispose);
    feed.bounds.value = {'a': left, 'player': right};
    StageLine line(String visible) => (
      actor: 'a',
      avatar: 'assets/images/portrait_male.png',
      portrait: '',
      listener: 'player',
      name: '石奎',
      full: '等一下',
      visible: visible,
      fontSize: 16.0,
      font: 'YoranSC',
      bottom: 48.0,
    );
    feed.line.value = line('等');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NovelStageView(
            screen: feed,
            child: const ColoredBox(color: Colors.white),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('石奎'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('target-avatar-assets/images/portrait_male.png'),
      ),
      findsOneWidget,
    );
    final first = tester.getTopLeft(find.text('石奎'));
    final bubble = find.byKey(const ValueKey('stage-white-bubble'));
    expect(
      tester.getBottomLeft(find.text('石奎')).dy,
      lessThan(tester.getTopLeft(bubble).dy),
    );
    expect(tester.widget<Text>(find.text('石奎')).style!.fontFamily, 'YoranUI');
    expect(first.dy, lessThan(left.top));
    feed.line.value = line('等一');
    await tester.pump();
    expect(tester.getTopLeft(find.text('石奎')), first);
    expect(find.text('等一'), findsOneWidget);
    feed.line.value = (
      actor: '',
      avatar: '',
      portrait: '',
      listener: '',
      name: '',
      full: '风起',
      visible: '风起',
      fontSize: 16.0,
      font: 'YoranSC',
      bottom: 48.0,
    );
    await tester.pumpAndSettle();
    expect(find.text('石奎'), findsNothing);
    expect(
      find.byKey(
        const ValueKey('target-avatar-assets/images/portrait_male.png'),
      ),
      findsNothing,
    );
    expect(find.text('风起'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('长对白 在边缘或立绘未就绪时也保留白色气泡 不提前渲染全文', (tester) async {
    final full = '先听我说' * 16;
    for (final head in [null, const Offset(15, 82), const Offset(790, 420)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StageCaption(
              head: head,
              line: (
                actor: '2',
                avatar: '',
                portrait: '',
                listener: 'player',
                name: '七娘',
                full: full,
                visible: '先听',
                fontSize: 16.0,
                font: 'YoranSC',
                bottom: 48.0,
              ),
            ),
          ),
        ),
      );
      final box = tester.widget<CustomPaint>(
        find.byKey(const ValueKey('stage-white-bubble')),
      );
      expect(box.painter, isNotNull);
      final span = tester.widget<Text>(find.text('先听')).textSpan! as TextSpan;
      final style = span.children!.first.style!;
      expect(style.fontFamily, 'YoranSC');
      expect(style.color, const Color(0xFF2C3135));
      expect(style.letterSpacing, .35);
      expect(find.text('先听'), findsOneWidget);
      expect(find.text(full), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}

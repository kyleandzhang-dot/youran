import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_text_parser.dart';

void main() {
  const parser = NovelTextParser();

  test('pairs at most two paragraphs and never crosses a storyboard checkpoint', () {
    final message = NovelMessage(
      id: '82', role: NovelMessageRole.assistant, content: '',
      sentenceItems: [
        for (var i = 0; i < 6; i++)
          NovelSentence(
            text: '第$i段。',
            storySourceStartSegment: i, storySourceEndSegment: i,
          ),
      ],
    );
    final pages = parser.buildSentences(
      message: message, isGenerating: false,
      storyboardShots: [
        {'shot_id': 1, 'reveal_after_segment': 0},
        {'shot_id': 2, 'reveal_after_segment': 3},
      ],
    );
    expect(pages.map((page) => page.text), [
      '第0段。\n第1段。', '第2段。',
      '第3段。\n第4段。', '第5段。',
    ]);
    expect(pages.first.sourceItemIndices, [0, 1]);
    expect(pages.first.storyDisplaySegment, 0);
    expect(pages.first.storySourceEndSegment, 1);
  });

  test('unknown speech keeps its bubble and legacy unresolved speech is restored', () {
    for (final json in [
      {'type': 'dialogue', 'speakerName': '老板', 'characterId': null},
      {'type': 'dialogue', 'speakerName': '', 'characterId': null},
      {'type': 'narration', 'speakerReason': 'speaker_unresolved_to_narration'},
    ]) {
      final sentence = NovelSentence.fromJson({
        ...json, 'currentSentence': '不好意思啊，这种事我不行。',
      });
      expect(sentence.isNarration, isFalse);
      expect(sentence.speakerName, '???');
      expect(sentence.characterId, isEmpty);
    }
    final narration = NovelSentence.fromJson({
      'type': 'narration', 'currentSentence': '听到“请人在文件上签字”这句。',
      'speakerReason': 'speaker_jsonl',
    });
    expect(narration.isNarration, isTrue);
  });

  test('each sentence has its own page and preserves speaker and source completion', () {
    final pages = parser.buildSentences(
      message: NovelMessage(
        id: '82',
        role: NovelMessageRole.assistant,
        content: '',
        sentenceItems: const [
          NovelSentence(text: '他合上本子。他露出为难的笑。',
            storySourceStartSegment: 10, storySourceEndSegment: 10),
          NovelSentence(text: '“帮人担保？我这把年纪，连自家孙子的事都记不全。”',
            type: 'dialogue', speakerName: '老板',
            storySourceStartSegment: 11, storySourceEndSegment: 11),
        ],
      ),
      isGenerating: false,
    );
    expect(pages.map((page) => page.text), [
      '他合上本子。', '他露出为难的笑。', '“帮人担保？',
      '我这把年纪，连自家孙子的事都记不全。”',
    ]);
    expect(pages.skip(2).every((page) => page.speakerName == '老板'), isTrue);
    expect(pages.map((page) => page.storySourceEndSegment), [-1, 10, -1, 11]);
    expect(pages.last.sourceItemIndices, [1]);
    expect(pages.map((page) => page.storyDisplaySegment), [10, 10, 11, 11]);
  });

  test('new streamed sentences never merge into the sentence already being read', () {
    NovelMessage message(List<NovelSentence> items) => NovelMessage(
      id: '1', role: NovelMessageRole.assistant, content: '', sentenceItems: items,
    );
    const first = NovelSentence(text: '他还是客气了。');
    final before = parser.buildSentences(message: message([first]), isGenerating: true);
    final after = parser.buildSentences(message: message([
      first, const NovelSentence(text: '他摆摆手。'),
    ]), isGenerating: true);
    expect(before.single.text, after.first.text);
    expect(after.length, 2);
  });
}

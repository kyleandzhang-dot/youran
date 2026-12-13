part of '../novel_widgets.dart';

/// Transparent scene dialogue, newest at the bottom; no panel or gradient.
class _NovelSceneChatLog extends StatelessWidget {
  const _NovelSceneChatLog({required this.controller, required this.maxHeight});
  final NovelGameController controller;
  final double maxHeight;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller.sceneChatHistory,
    builder: (context, entries, _) {
      if (entries.isEmpty) return const SizedBox.shrink();
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView.builder(
          key: const ValueKey('novel-scene-chat-history'),
          primary: false, reverse: true, shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[entries.length - index - 1];
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${entry.isPrivate ? '私聊 · ' : ''}${entry.speaker}：',
                  style: TextStyle(color: entry.isPrivate ? const Color(0xAAE1D5F3) : const Color(0xAAD2E8D7),
                    fontWeight: FontWeight.w600)),
                TextSpan(text: entry.text),
              ]), style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 10.5,
                height: 1.35, fontWeight: FontWeight.w500,
                shadows: [Shadow(color: Color(0x66000000), blurRadius: 2, offset: Offset(0, 1))])),
            );
          },
        ),
      );
    },
  );
}

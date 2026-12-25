import 'package:flutter/material.dart';
import '../../dream_theme.dart';
import 'novel_settings_service.dart';

class BehaviorModelPicker extends StatelessWidget {
  const BehaviorModelPicker({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: NovelSettingsService.behaviorModel,
      builder: (context, selected, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CharacterStylePicker(),
          const SizedBox(height: 16),
          Text(
            '行为模型',
            style: TextStyle(
              color: DreamTheme.text,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            selected == 'cloud'
                ? 'NPC 自主行动和交谈使用个人云端 API，按调用计费。空闲时也会产生费用。'
                : '本地性能档支持场景识图。选云端后，NPC 自主行为使用个人 API 计费。玩家对话始终使用云端。',
            style: TextStyle(
              color: DreamTheme.muted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: DreamTheme.field,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  for (final option
                      in NovelSettingsService.behaviorLabels.entries)
                    Expanded(
                      child: Semantics(
                        selected: selected == option.key,
                        button: true,
                        child: Material(
                          color: selected == option.key
                              ? DreamTheme.accent.withValues(alpha: .15)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(9),
                            onTap: () async {
                              try {
                                await NovelSettingsService.saveBehaviorModel(
                                  option.key,
                                );
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.maybeOf(
                                    context,
                                  )?.showSnackBar(
                                    const SnackBar(
                                      content: Text('行为模型保存失败，请重试'),
                                    ),
                                  );
                                }
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                children: [
                                  Text(
                                    option.value,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: selected == option.key
                                          ? DreamTheme.accent
                                          : DreamTheme.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    option.key == 'cloud'
                                        ? '个人 API'
                                        : option.key,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: selected == option.key
                                          ? DreamTheme.accent
                                          : DreamTheme.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class CharacterStylePicker extends StatelessWidget {
  const CharacterStylePicker({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: NovelSettingsService.characterStyle,
    builder: (context, selected, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: NovelSettingsService.sceneEffects,
          builder: (context, enabled, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('场景特效'),
            subtitle: const Text('微缩虚化、柔化、调色与暗角'),
            value: enabled,
            onChanged: NovelSettingsService.saveSceneEffects,
          ),
        ),
        Text(
          '角色画质',
          style: TextStyle(
            color: DreamTheme.text,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final style in NovelSettingsService.characterStyles.entries)
              Expanded(
                child: TextButton(
                  key: ValueKey('character-style-${style.key}'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: selected == style.key
                        ? DreamTheme.accent
                        : DreamTheme.text,
                    backgroundColor: selected == style.key
                        ? DreamTheme.accent.withValues(alpha: .15)
                        : DreamTheme.field,
                  ),
                  onPressed: () async {
                    try {
                      await NovelSettingsService.saveCharacterStyle(style.key);
                    } catch (_) {
                      if (context.mounted)
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(content: Text('角色画质保存失败，请重试')),
                        );
                    }
                  },
                  child: Text(style.value),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

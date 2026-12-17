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
            '用于 NPC 自主行动和交谈。玩家对话仍使用大模型 API。',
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
                                    option.key,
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

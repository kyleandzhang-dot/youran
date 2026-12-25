import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youran_ai/features/novel/behavior_model_picker.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';

void main() {
  testWidgets('行为模型默认性能，各入口同步并记住上次选择', (tester) async {
    final original = SharedPreferencesAsyncPlatform.instance;
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() {
      SharedPreferencesAsyncPlatform.instance = original;
      NovelSettingsService.characterStyle.value = 'clear';
      NovelSettingsService.behaviorModel.value = '4B';
    });
    final settings = NovelSettingsService();
    await NovelSettingsService.loadBehaviorModel();
    expect(settings.npcModel, '4B');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 256, child: BehaviorModelPicker()),
        ),
      ),
    );
    for (final entry in {'节能': '0.8B', '均衡': '2B', '云端': 'cloud', '性能': '4B'}.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(settings.npcModel, entry.value);
      if (entry.value == 'cloud') {
        expect(find.textContaining('空闲时也会产生费用'), findsOneWidget);
      }
      NovelSettingsService.behaviorModel.value = '';
      await NovelSettingsService.loadBehaviorModel();
      expect(settings.npcModel, entry.value);
    }
    for (final style in NovelSettingsService.characterStyles.entries) {
      await tester.tap(find.text(style.value));
      await tester.pumpAndSettle();
      expect(NovelSettingsService.characterStyle.value, style.key);
      NovelSettingsService.characterStyle.value = '';
      await NovelSettingsService.loadBehaviorModel();
      expect(NovelSettingsService.characterStyle.value, style.key);
    }
    await settings.setNpcModel('invalid');
    expect(settings.npcModel, '4B');
    settings.dispose();
  });
}

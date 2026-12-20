import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youran_ai/dream_theme.dart';
import 'package:youran_ai/features/novel/novel_bgm_service.dart';
import 'package:youran_ai/features/novel/novel_game_controller.dart';
import 'package:youran_ai/features/novel/novel_models.dart';
import 'package:youran_ai/features/novel/novel_settings_service.dart';
import 'package:youran_ai/features/novel/novel_sheets.dart';

class _Settings extends ChangeNotifier implements NovelSettingsService {
  @override
  String artStyle = 'anime';
  @override
  String fontKey = 'font-hei';
  @override
  String? get fontFamily => null;
  @override
  String textSpeedKey = 'standard';
  @override
  int get textSpeedCps =>
      NovelSettingsService.textSpeedCpsValues[textSpeedKey]!;
  @override
  double fontSize = 13;
  @override
  bool enable3DEffect = false;
  @override
  bool typingSoundEnabled = true;
  @override
  bool weatherEffectsEnabled = true;
  @override
  Future<void> setFontSize(double value) async {
    fontSize = value;
    notifyListeners();
  }

  @override
  Future<void> setFont(String value) async {
    fontKey = value;
    notifyListeners();
  }

  @override
  Future<void> setTextSpeed(String value) async {
    textSpeedKey = value;
    notifyListeners();
  }

  @override
  Future<void> setEnable3DEffect(bool value) async {
    enable3DEffect = value;
    notifyListeners();
  }

  @override
  Future<void> setTypingSoundEnabled(bool value) async {
    typingSoundEnabled = value;
    notifyListeners();
  }

  @override
  Future<void> setWeatherEffectsEnabled(bool value) async {
    weatherEffectsEnabled = value;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError(i.memberName.toString());
}

class _Sound implements NovelBgmService {
  @override
  bool enabled = true;
  bool stopped = false;
  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }

  @override
  Future<void> stopTypingSound() async {
    stopped = true;
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError(i.memberName.toString());
}

class _Controller extends ChangeNotifier implements NovelGameController {
  @override
  final settings = _Settings();
  @override
  final _Sound bgm = _Sound();
  @override
  NovelScenario? scenario;
  @override
  bool isChangingModel = false;
  @override
  String currentNovelModel = 'a';
  @override
  List<NovelModelOption> availableModels = const [
    NovelModelOption(id: 'a', name: '默认模型'),
    NovelModelOption(id: 'b', name: '测试模型'),
  ];
  @override
  Future<void> setNovelModel(String id) async {
    currentNovelModel = id;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError(i.memberName.toString());
}

void main() {
  for (final size in [
    const Size(1320, 744),
    const Size(320, 640),
    const Size(812, 375),
  ]) {
    testWidgets('Preferences at $size', (tester) async {
      final controller = _Controller();
      bool immersive = false;
      DreamTheme.day.value = size.width > 900;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        DreamTheme.day.value = false;
        controller.settings.dispose();
        controller.dispose();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showNovelSettingsSheet(
                  context,
                  controller,
                  immersiveMode: immersive,
                  onReadingModeChanged: (value) async {
                    immersive = value;
                  },
                ),
                child: const Text('设置'),
              ),
            ),
          ),
        ),
      );
      Future<void> choose(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      final panel = find.byWidgetPredicate(
        (w) => w is Material && w.color == DreamTheme.panel && w.elevation == 10,
      );
      final moving = tester.getRect(panel);
      expect(moving.left, lessThan(size.width));
      expect(moving.right, greaterThan(size.width));
      await tester.pumpAndSettle();
      expect(tester.getRect(panel).right, closeTo(size.width, .01));
      expect(find.text('偏好设置'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Material && w.color == DreamTheme.panel && w.elevation == 10,
        ),
        findsOneWidget,
      );
      await choose(find.text('沉浸'));
      expect(immersive, isTrue);
      await choose(find.byTooltip('增大字号'));
      expect(controller.settings.fontSize, 14);
      await choose(find.text('宋体'));
      expect(controller.settings.fontKey, 'font-song');
      await choose(find.text('即时'));
      expect(controller.settings.textSpeedKey, 'instant');
      if (size.height < 520) await choose(find.text('画面与声音'));
      await choose(find.text('画面风格'));
      expect(find.text('梦幻'), findsOneWidget);
      await choose(find.text('画面风格'));
      await choose(find.text('3D 效果'));
      await choose(find.text('天气特效'));
      await choose(find.text('背景音乐'));
      await choose(find.text('打字音效'));
      expect(controller.settings.enable3DEffect, isTrue);
      expect(controller.settings.weatherEffectsEnabled, isFalse);
      expect(controller.bgm.enabled, isFalse);
      expect(controller.bgm.stopped, isTrue);
      await choose(find.text('生成模型'));
      await choose(find.text('测试模型'));
      expect(controller.currentNovelModel, 'b');
      expect(find.text('开发者测试'), findsNothing);
      await choose(find.byTooltip('关闭偏好设置'));
      expect(find.text('偏好设置'), findsNothing);
    });
  }
}

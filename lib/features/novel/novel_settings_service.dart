import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NovelSettingsService extends ChangeNotifier {
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  // 默认剧情阅读字体使用系统黑体；用户可在设置中切换四种字体。
  String fontKey = 'font-hei';
  double fontSize = 13;
  String themeKey = 'theme-glass';
  String customBackground = '';
  String artStyle = 'anime';
  bool weatherEffectsEnabled = true;
  // Previously enabled by default. Billed illustrations now require a new opt-in.
  static const _illustrationsKey = 'novel-story-illustrations-opt-in';
  bool storyIllustrations = false;
  Future<void> setStoryIllustrations(bool enabled) async {
    storyIllustrations = enabled;
    notifyListeners();
    await _prefs.setBool(_illustrationsKey, enabled);
  }

  bool stageCamera = true;
  Future<void> setStageCamera(bool enabled) async {
    stageCamera = enabled;
    notifyListeners();
    await _prefs.setBool('novel-stage-camera', enabled);
  }

  bool typingSoundEnabled = true;
  // 新增：3D视差效果，默认关闭
  bool enable3DEffect = false; 
  // 文字播放速度与网络流速彻底解耦。0 表示整页立即显示。
  String textSpeedKey = 'standard';

  static const Map<String, int> textSpeedCpsValues = <String, int>{
    'instant': 0,
    'fast': 52,
    'standard': 36,
    'slow': 22,
  };

  static const Map<String, String> textSpeedLabels = <String, String>{
    'instant': '即时',
    'fast': '快速',
    'standard': '标准',
    'slow': '慢速',
  };

  int get textSpeedCps => textSpeedCpsValues[textSpeedKey] ?? 36;

  String get textSpeedLabel => textSpeedLabels[textSpeedKey] ?? '标准';

  static final sceneEffects = ValueNotifier<bool>(false);
  static Future<void> saveSceneEffects(bool value) async {
    sceneEffects.value = value;
    await SharedPreferencesAsync().setBool('novel-scene-effects', value);
  }
  static const characterStyles = {'clear': '清晰', 'fine': '细像素', 'pixel': '像素'};
  static final characterStyle = ValueNotifier<String>('clear');
  static const _styleKey = 'novel-character-render-style';

  static Future<void> saveCharacterStyle(String style) async {
    if (!characterStyles.containsKey(style)) return;
    await SharedPreferencesAsync().setString(_styleKey, style);
    characterStyle.value = style;
  }

  static const behaviorLabels = {'0.8B': '节能', '2B': '均衡', '4B': '性能', 'cloud': '云端'};
  // Keep the vision trial independent of the previous text-only preference.
  static const _behaviorKey = 'novel-local-npc-vision-model';
  static final behaviorModel = ValueNotifier<String>('4B');
  String get npcModel => behaviorModel.value;

  static Future<void> loadBehaviorModel() async {
    final prefs = SharedPreferencesAsync();
    sceneEffects.value = await prefs.getBool('novel-scene-effects') ?? false;
    final style = await prefs.getString(_styleKey);
    characterStyle.value = characterStyles.containsKey(style) ? style! : 'clear';
    final saved = await prefs.getString(_behaviorKey);
    behaviorModel.value = behaviorLabels.containsKey(saved) ? saved! : '4B';
  }

  static Future<void> saveBehaviorModel(String value) async {
    if (!behaviorLabels.containsKey(value)) return;
    await SharedPreferencesAsync().setString(_behaviorKey, value);
    behaviorModel.value = value;
  }

  Future<void> setNpcModel(String value) => saveBehaviorModel(value);

  Future<void> load() async {
    await loadBehaviorModel();
    fontKey = await _prefs.getString('novel-font') ?? 'font-hei';
    final savedFontSize = await _prefs.getInt('novel-size') ?? 13;
    fontSize = savedFontSize.clamp(8, 20).toDouble();
    if (savedFontSize != fontSize.round()) {
      await _prefs.setInt('novel-size', fontSize.round());
    }
    themeKey = await _prefs.getString('novel-theme') ?? 'theme-glass';
    // 旧版本的绿色阅读主题不再属于当前小说美术体系，自动迁移到深色玻璃主题。
    if (themeKey == 'theme-green') {
      themeKey = 'theme-glass';
      await _prefs.setString('novel-theme', themeKey);
    }
    customBackground = await _prefs.getString('novel-custom-bg') ?? '';
    artStyle = await _prefs.getString('novel-art-style') ?? 'anime';
    weatherEffectsEnabled =
        await _prefs.getBool('novel-weather-effects-enabled') ?? true;
    stageCamera = await _prefs.getBool('novel-stage-camera') ?? true;
    storyIllustrations = await _prefs.getBool(_illustrationsKey) ?? false;
    typingSoundEnabled =
        await _prefs.getBool('novel-typing-sound-enabled') ?? true;
    
    // 读取 3D 效果状态，如果没有记录则回退到默认的 false
    enable3DEffect = 
        await _prefs.getBool('novel-enable-3d-effect') ?? false;

    textSpeedKey =
        await _prefs.getString('novel-text-speed') ?? 'standard';
    if (!textSpeedCpsValues.containsKey(textSpeedKey)) {
      textSpeedKey = 'standard';
      await _prefs.setString('novel-text-speed', textSpeedKey);
    }
    // 剧情阅读字体支持：黑体 / MiSans / 宋体 / 文楷。
    // 兼容旧版本曾使用过的 key；未知 key 回到默认系统黑体。
    fontKey = switch (fontKey) {
      'font-sans' => 'font-hei',
      'font-serif' || 'font-songti' => 'font-song',
      'font-kai' => 'font-wenkai',
      'font-hei' || 'font-misans' || 'font-song' || 'font-wenkai' => fontKey,
      _ => 'font-hei',
    };
    await _prefs.setString('novel-font', fontKey);
    // 兼容旧 Flutter 版本曾使用的画风 key，统一到 Vue 当前四种风格。
    if (artStyle == '3d') artStyle = 'stylized_3d';
    if (artStyle == 'real') artStyle = 'realistic';
    notifyListeners();
  }

  Future<void> setFont(String value) async {
    const allowed = <String>{
      'font-hei',
      'font-misans',
      'font-song',
      'font-wenkai',
    };
    fontKey = allowed.contains(value) ? value : 'font-hei';
    await _prefs.setString('novel-font', fontKey);
    notifyListeners();
  }

  static const Map<String, String> fontLabels = <String, String>{
    'font-hei': '黑体',
    'font-misans': 'MiSans',
    'font-song': '宋体',
    'font-wenkai': '文楷',
  };

  Future<void> setFontSize(double value) async {
    fontSize = value.clamp(8.0, 20.0).toDouble();
    await _prefs.setInt('novel-size', fontSize.round());
    notifyListeners();
  }

  Future<void> setTheme(String value) async {
    themeKey = value;
    await _prefs.setString('novel-theme', value);
    notifyListeners();
  }

  Future<void> setArtStyle(String value) async {
    artStyle = value;
    await _prefs.setString('novel-art-style', value);
    notifyListeners();
  }

  Future<void> setWeatherEffectsEnabled(bool value) async {
    weatherEffectsEnabled = value;
    await _prefs.setBool('novel-weather-effects-enabled', value);
    notifyListeners();
  }

  Future<void> setTypingSoundEnabled(bool value) async {
    typingSoundEnabled = value;
    await _prefs.setBool('novel-typing-sound-enabled', value);
    notifyListeners();
  }

  // 新增：设置 3D 效果并持久化保存
  Future<void> setEnable3DEffect(bool value) async {
    enable3DEffect = value;
    await _prefs.setBool('novel-enable-3d-effect', value);
    notifyListeners();
  }

  Future<void> setTextSpeed(String value) async {
    textSpeedKey = textSpeedCpsValues.containsKey(value) ? value : 'standard';
    await _prefs.setString('novel-text-speed', textSpeedKey);
    notifyListeners();
  }

  Future<void> setCustomBackground(String value) async {
    customBackground = value;
    if (value.isEmpty) {
      await _prefs.remove('novel-custom-bg');
    } else {
      await _prefs.setString('novel-custom-bg', value);
    }
    notifyListeners();
  }

  String? get fontFamily {
    return switch (fontKey) {
      // 黑体使用当前平台默认 sans-serif 字体。
      'font-hei' => null,
      'font-misans' => 'NovelMiSans',
      'font-song' => 'WenJinMinchoP0',
      'font-wenkai' => 'LXGWWenKaiGBScreen',
      // 异常 key 与未加载状态都回到默认系统黑体。
      _ => null,
    };
  }

  Color get backgroundColor {
    return switch (themeKey) {
      'theme-fresh' => const Color(0xFFFFFFFF),
      'theme-dark' => const Color(0xFF1E1E1E),
      // 兼容极旧 key：即使未经过 load() 迁移，也不再回退到绿色。
      'theme-green' => const Color(0xFF15120F),
      'theme-sepia' => const Color(0xFFF6EFE0),
      _ => const Color(0xFF15120F),
    };
  }

  bool get isDark => themeKey == 'theme-dark' || themeKey == 'theme-glass';
}
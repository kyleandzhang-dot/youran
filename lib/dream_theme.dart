import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The library and its dialogs have their own appearance. Story scenes keep
/// their original lighting and HUD colors.
abstract final class DreamTheme {
  static const _key = 'dream_library_day';
  static final day = ValueNotifier<bool>(false);
  static bool get light => day.value;

  static Future<void> restore() async {
    try {
      day.value = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    } catch (error) {
      debugPrint('读取外观设置失败: $error');
    }
  }

  static Future<void> toggle() async {
    day.value = !light;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, light);
    } catch (error) {
      debugPrint('保存外观设置失败: $error');
    }
  }

  static Color get page => light ? Colors.white : const Color(0xff111212);
  static Color get panel => light ? Colors.white : const Color(0xff191a1a);
  static Color get field => light ? const Color(0xfff3f5f4) : const Color(0xff252626);
  static Color get ink => light ? const Color(0xff202523) : Colors.white;
  static Color get text => light ? ink : const Color(0xfff2f2f4);
  static Color get muted => light ? const Color(0xff636c67) : const Color(0xffa5a7a7);
  static Color get line => light ? const Color(0xffe3e7e5) : const Color(0x20ffffff);
  // App-wide accents. Keep text on white darker than filled buttons.
  static const green = Color(0xff8add7d);
  static const greenInk = Color(0xff32742f);
  static const onGreen = Color(0xff10210e);
  static const greenSoft = Color(0xfff1f8ef);
  static const greenLine = Color(0xffd7e8d2);
  static Color get accent => light ? greenInk : green;
  static Color get error => light ? const Color(0xffad3333) : const Color(0xffff9187);
  static Color get scrim => Colors.black.withOpacity(light ? .27 : .66);
}

import 'dart:io';

import 'package:flutter/services.dart';

/// Windows 标题栏跟随**应用**主题。
///
/// runner 里 `UpdateTheme` 跟的是系统深浅（注册表），应用内切浅色时
/// 标题栏还是黑的 —— 切换会显得「没切干净」。这里把当前的底色下发，
/// 原生侧用 DWMWA_CAPTIONCOLOR 精确涂上，同时切系统按钮前景。
///
/// 其他平台是空操作；通道失败（老系统不认识 CAPTIONCOLOR）只丢样式，
/// 不影响功能。
class WindowsWindowTheme {
  static const MethodChannel _channel = MethodChannel('lightcone/window');

  /// 让标题栏匹配 [brightness]，底色用 [captionColor]（主题的 bg）。
  static Future<void> applyCaption(
    Brightness brightness,
    Color captionColor,
  ) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>('setCaptionTheme', <String, Object>{
        'dark': brightness == Brightness.dark,
        'color': captionColor.toARGB32(),
      });
    } on PlatformException {
      // 标题栏样式失败是装饰问题，吞掉。
    } on MissingPluginException {
      // 单测 / 预览环境没有 runner。
    }
  }
}

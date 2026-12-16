import 'dart:io';

import 'package:flutter/material.dart';

import 'palettes.dart';
import 'tone.dart';

/// 构建应用主题：配色（[palette]）决定颜色，控件形制交给 Material 3 默认。
///
/// 从 main.dart 挪出来单独成文件：设置页与测试都要引用。
///
/// 配色的语义令牌（[ToneSet]）映射进 Material 的 [ColorScheme]，让组件
/// 不改一行就吃到新配色；组件层只管「颜色映射不到的地方」，形状一律
/// 不覆盖 —— 胶囊按钮、28 圆角对话框、全圆分段指示都是 M3 原生形，
/// 与 Android 端观感一致。
ThemeData buildTheme(Brightness brightness, ThemePalette palette) {
  // 有显式令牌就按令牌来（Tauri 配色的语义令牌）；没有才回退到种子推导。
  final raw = palette.tones?.of(brightness);
  final tones = raw == null ? null : softenTones(raw, brightness);
  final isDark = brightness == Brightness.dark;
  final scheme = tones != null
      ? colorSchemeFromTones(tones, brightness)
      : ColorScheme.fromSeed(
          seedColor: palette.seed,
          brightness: brightness,
          surface: isDark ? palette.darkSurface : const Color(0xFFF7F8FC),
        );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    extensions: tones == null
        ? null
        : <ThemeExtension<dynamic>>[ToneTokens.of(tones, brightness)],
  );

  // 令牌比 Material 多两级面：Card 默认拿 surfaceContainerLow（= panel），
  // 暗色下离 bg 只差 6 个色阶，网格上卡片看不出边界。软卡体系
  // （面 / 悬停面 / 发丝线 / 柔投影按明暗分配）在这里统一铺好。
  final themed = tones == null
      ? base
      : base.copyWith(
          cardTheme: CardThemeData(
            color: tones.cardFace(brightness),
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.transparent,
            elevation: 0,
            margin: EdgeInsets.zero,
            // 描边按明暗决定：浅色交给投影，深色留一条发丝线。
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ToneLayers.cardRadius),
              side: BorderSide(
                color: tones.cardLine(brightness) ?? const Color(0x00000000),
              ),
            ),
          ),
          dividerTheme: DividerThemeData(color: tones.hair, thickness: 1, space: 1),
          appBarTheme: AppBarThemeData(
            backgroundColor: tones.bg,
            foregroundColor: tones.fg,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: false,
          ),
          // 选中胶囊 / 分段指示不覆盖：M3 取 secondaryContainer，那里
          // 已经是强调色淡染（见 colorSchemeFromTones）。
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: tones.panel,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
          ),
          navigationRailTheme: NavigationRailThemeData(
            backgroundColor: tones.panel,
          ),
          // 圆角交给 M3（28）；这里只把面换成面板色、关掉表面染色。
          dialogTheme: DialogThemeData(
            backgroundColor: tones.panel,
            surfaceTintColor: Colors.transparent,
          ),
          bottomSheetTheme: const BottomSheetThemeData(
            surfaceTintColor: Colors.transparent,
          ),
        );

  if (!Platform.isWindows) return themed;
  // Windows 默认的 Roboto/Segoe UI 对中文会落到不同的系统回退字体，
  // 同一段文字里中英混排容易粗细不一致。桌面统一用雅黑系。
  const fallback = ['Microsoft YaHei', 'Segoe UI', 'Segoe UI Emoji'];
  return themed.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'Microsoft YaHei UI',
      fontFamilyFallback: fallback,
    ),
    primaryTextTheme: base.primaryTextTheme.apply(
      fontFamily: 'Microsoft YaHei UI',
      fontFamilyFallback: fallback,
    ),
  );
}

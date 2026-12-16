import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'tone.dart';

/// 毛玻璃表面：BackdropFilter 模糊 + 主题 tint 渐变 + 发丝线描边。
///
/// 液态玻璃的第一档；折射 shader（`ImageFilter.shader`）仅 Impeller 可用，
/// 等 Windows 端真机验证后再议，本组件先保证三档兼容（Android/iOS 开模糊，
/// 桌面自动降级为不透明面板底，视觉与 `navigationBarTheme` 现状一致）。
///
/// 调用方把设置开关传进 [enabled]；[blurOverride] 供测试强制走模糊分支
/// （widget 测试跑在桌面 host 上，平台判断恒为降级）。
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    required this.enabled,
    this.borderRadius,
    this.dark = false,
    this.blur = 16,
    this.blurOverride,
  });

  final Widget child;

  /// null = 不裁圆角（全宽条，如检视器顶栏）。
  final BorderRadius? borderRadius;

  /// 压在图片上的浮层（检视器顶栏）用黑 tint；主题浮层（导航/搜索框）
  /// 用 panel tint —— 深浅主题切换自动跟随。
  final bool dark;

  /// 模糊半径。太大每帧重采样贵（搜索框聚焦就掉帧），太轻玻璃感弱；
  /// 16 是实测平衡点（与 R-18 封面模糊同量级）。
  final double blur;

  /// 设置开关（`AppSettings.glassEffect`）。
  final bool enabled;

  /// 非空时直接决定是否模糊，忽略平台与 [enabled]。
  final bool? blurOverride;

  @override
  Widget build(BuildContext context) {
    final tones = context.tones;
    final platformOk = Platform.isAndroid || Platform.isIOS;
    final useBlur = (blurOverride ?? (enabled && platformOk)) && blur > 0;

    // tint 越淡背景越透 —— 玻璃感来自「透出」而不是「盖住」；
    // 顶部比底部略深一点，模拟玻璃的厚度。
    final Color baseTint;
    final Color borderColor;
    if (dark) {
      baseTint = Colors.black.withValues(alpha: 0.32);
      borderColor = Colors.white.withValues(alpha: 0.16);
    } else {
      baseTint = tones.panel.withValues(alpha: 0.52);
      borderColor = tones.hair.withValues(alpha: 0.9);
    }
    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          baseTint,
          baseTint.withValues(alpha: baseTint.a * 0.72),
        ],
      ),
      border: Border.fromBorderSide(BorderSide(color: borderColor, width: 1)),
    );

    final content = DecoratedBox(decoration: decoration, child: child);
    if (!useBlur) {
      // 降级：不透明面板底 —— 桌面端/关开关时视觉与主题现状一致。
      final fallback = dark ? Colors.black.withValues(alpha: 0.9) : tones.panel;
      return ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.zero,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fallback,
            border: Border.fromBorderSide(
              BorderSide(color: borderColor, width: 1),
            ),
          ),
          child: child,
        ),
      );
    }
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.zero,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: content,
      ),
    );
  }
}

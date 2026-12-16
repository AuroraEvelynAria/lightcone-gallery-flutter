import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lightcone_flutter/ui/app_theme.dart';
import 'package:lightcone_flutter/ui/palettes.dart';
import 'package:lightcone_flutter/ui/tone.dart';

/// 主题构建器：控件形制交给 M3 默认，深浅切换逐帧插值。
void main() {
  final palette = kThemePalettes.first; // ARCHIVE

  testWidgets('按钮渲染成 M3 胶囊（不覆盖形状）', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light, palette),
        home: Scaffold(
          body: FilledButton(onPressed: () {}, child: const Text('probe')),
        ),
      ),
    );
    final materials = tester.widgetList<Material>(
      find.descendant(
        of: find.byType(FilledButton),
        matching: find.byType(Material),
      ),
    );
    expect(materials.first.shape, isA<StadiumBorder>());
  });

  test('对话框圆角交给 M3（组件默认 28，主题不覆盖）', () {
    final theme = buildTheme(Brightness.light, palette);
    expect(theme.dialogTheme.shape, isNull);
  });

  test('secondaryContainer 是强调色淡染的面，选中态可见', () {
    final tones = palette.tones!;
    final softSet = softenTones(tones.light, Brightness.light);
    final theme = buildTheme(Brightness.light, palette);

    // M3 的分段按钮 / 芯片 / 底部导航选中态取这个槽位，映射成近白的话
    // 选中态会隐形。
    expect(
      theme.colorScheme.secondaryContainer,
      Color.alphaBlend(
        softSet.accent.withValues(alpha: 0.16),
        softSet.panelHi,
      ),
    );
    expect(
      theme.colorScheme.secondaryContainer,
      isNot(theme.colorScheme.surface),
    );
  });

  testWidgets('深浅切换是逐帧插值，不是硬切', (tester) async {
    // 记录过渡过程中每一帧的底色：MaterialApp 的 AnimatedTheme 每个动画
    // tick 都会重建子树，探针在这里把当帧颜色抄下来。
    final frames = <Color>[];
    var mode = ThemeMode.light;
    // pumpWidget 之前 setter 还不存在，跑完第一帧就会赋上真值。
    late StateSetter setModalState;

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setter) {
          setModalState = setter;
          return MaterialApp(
            theme: buildTheme(Brightness.light, palette),
            darkTheme: buildTheme(Brightness.dark, palette),
            themeMode: mode,
            themeAnimationDuration: const Duration(milliseconds: 380),
            home: Builder(
              builder: (context) {
                frames.add(Theme.of(context).scaffoldBackgroundColor);
                return const SizedBox.expand();
              },
            ),
          );
        },
      ),
    );
    final lightEnd = frames.single;

    setModalState(() => mode = ThemeMode.dark);
    // 先推一帧零时长（didUpdateWidget 在这里启动动画，t=0 仍是起点色），
    // 之后每次推 100ms 各记录一个过渡帧，最后一步推过 380ms 收尾。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 380));
    final darkEnd = frames.last;

    final midFrames = frames.sublist(2, frames.length - 1);
    expect(midFrames, isNotEmpty, reason: '动画至少要产出几个中间帧');
    for (final color in midFrames) {
      expect(color, isNot(lightEnd), reason: '过渡帧不该还停在起点色');
      expect(color, isNot(darkEnd), reason: '过渡帧不该提前硬切到终点色');
    }
    expect(lightEnd, isNot(darkEnd));
  });
}

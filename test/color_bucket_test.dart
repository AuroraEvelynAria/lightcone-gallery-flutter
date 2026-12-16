import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/color_bucket.dart';

/// 主色调归类的纯函数测试：桶边界（色相切分、低饱和、暗橙黄=棕）
/// 与「按饱和度加权选主色」两个最容易错的地方。
void main() {
  /// 造一张未预乘 RGBA 的纯色图（4 字节 [R,G,B,A]）。
  Uint8List solid(int r, int g, int b, {int n = 16}) => Uint8List.fromList([
    for (var i = 0; i < n; i++) ...[r, g, b, 255],
  ]);

  group('bucketOfHsv：色相边界', () {
    test('纯红/纯蓝/纯绿落在各自的桶', () {
      expect(bucketOfHsv(0, 1, 1), ColorBucket.red);
      expect(bucketOfHsv(210, 1, 1), ColorBucket.blue);
      expect(bucketOfHsv(120, 1, 1), ColorBucket.green);
    });

    test('红在 345° 处绕回 0°，两端都算红', () {
      expect(bucketOfHsv(350, 1, 1), ColorBucket.red);
      expect(bucketOfHsv(10, 1, 1), ColorBucket.red);
    });

    test('粉：310°~345°（不跟紫红混淆）', () {
      expect(bucketOfHsv(320, 0.4, 1), ColorBucket.pink);
    });

    test('青在 165°~200°，绿蓝分界不吞它', () {
      expect(bucketOfHsv(180, 1, 1), ColorBucket.cyan);
      expect(bucketOfHsv(150, 1, 1), ColorBucket.green);
      expect(bucketOfHsv(220, 1, 1), ColorBucket.blue);
    });

    test('暗橙黄 = 棕；亮橙黄 = 橙黄', () {
      expect(bucketOfHsv(30, 0.8, 0.9), ColorBucket.orange);
      expect(bucketOfHsv(30, 0.8, 0.3), ColorBucket.brown);
    });

    test('低饱和 / 近黑 → 黑白灰一档', () {
      expect(bucketOfHsv(0, 0.05, 0.5), ColorBucket.neutral); // 灰
      expect(bucketOfHsv(210, 0.02, 0.8), ColorBucket.neutral); // 冷灰
      expect(bucketOfHsv(30, 0.9, 0.03), ColorBucket.neutral); // 近黑
    });
  });

  group('computeDominantColorFromPixels：主色加权', () {
    test('纯色图的桶与主色一致', () {
      final result = computeDominantColorFromPixels(solid(0, 0, 255));
      expect(result.bucket, ColorBucket.blue);
      // 主色是桶内像素的平均值，纯色图就是原色
      expect(result.argb & 0xFFFFFF, 0x0000FF);
    });

    test('大面积灰底压不过一小块饱和主体色', () {
      // 8 份灰 + 2 份红（彩色占比 20%）：只对彩色像素投票，红赢
      final pixels = <int>[
        ...solid(200, 200, 200, n: 8),
        ...solid(255, 0, 0, n: 2),
      ];
      final result = computeDominantColorFromPixels(Uint8List.fromList(pixels));
      expect(result.bucket, ColorBucket.red);
    });

    test('彩色占比低于 5% → 整张算黑白灰（线稿 / 素材）', () {
      // 30 份灰 + 1 份红（彩色占比 3.2%）
      final pixels = <int>[
        ...solid(200, 200, 200, n: 30),
        ...solid(255, 0, 0, n: 1),
      ];
      final result = computeDominantColorFromPixels(Uint8List.fromList(pixels));
      expect(result.bucket, ColorBucket.neutral);
    });

    test('全透明像素不给结果，落回中性灰兜底', () {
      final transparent = Uint8List.fromList([
        for (var i = 0; i < 8; i++) ...[0, 0, 0, 0],
      ]);
      final result = computeDominantColorFromPixels(transparent);
      expect(result.bucket, ColorBucket.neutral);
      expect(result.argb, 0xFF808080);
    });
  });
}

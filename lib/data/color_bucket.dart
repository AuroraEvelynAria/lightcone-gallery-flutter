/// 图库条目的**主色调**：Bing 式颜色筛选的取值域与归类算法。
///
/// 归类口径（先看饱和/明度，再看色相）：
/// - 低饱和（s < 0.13）或近黑（v < 0.06）→ **黑白灰**一档 —— 对画库来说
///   「黑白漫画 / 线稿 / 透明底素材」是同一类需求，不值得拆三档；
/// - 橙黄色相里偏暗（v < 0.45）的单独拎成 **棕**，不然深色插图全挤进橙黄；
/// - 其余按色相切：红 [345°,15°)、橙黄 [15°,65°)、绿 [65°,165°)、
///   青 [165°,200°)、蓝 [200°,260°)、紫 [260°,310°)、粉 [310°,345°)。
///
/// 主色不是「出现最多的颜色」而是**加权最多**：彩色像素按饱和度加权，
/// 避免一张蓝底大图被大量灰白的背景像素抢走主色。
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// 桶 id 常量（入库的是它，别用字符串）。
abstract final class ColorBucket {
  static const neutral = 0; // 黑白灰
  static const red = 1;
  static const orange = 2; // 橙黄
  static const green = 3;
  static const cyan = 4;
  static const blue = 5;
  static const purple = 6;
  static const pink = 7;
  static const brown = 8;
}

/// 一个桶在 UI 里的展示信息：id / 中文名 / swatch 色值。
class ColorBucketInfo {
  const ColorBucketInfo(this.id, this.label, this.swatch);

  final int id;
  final String label;
  final int swatch;
}

/// 全部桶的展示清单（顺序即 UI 顺序，「全部」由调用方自己加）。
const List<ColorBucketInfo> kColorBuckets = [
  ColorBucketInfo(ColorBucket.neutral, '黑白灰', 0xFF8D8D8D),
  ColorBucketInfo(ColorBucket.red, '红', 0xFFE5484D),
  ColorBucketInfo(ColorBucket.orange, '橙黄', 0xFFF5A524),
  ColorBucketInfo(ColorBucket.green, '绿', 0xFF46A758),
  ColorBucketInfo(ColorBucket.cyan, '青', 0xFF00A2C7),
  ColorBucketInfo(ColorBucket.blue, '蓝', 0xFF3E63DD),
  ColorBucketInfo(ColorBucket.purple, '紫', 0xFF8E4EC6),
  ColorBucketInfo(ColorBucket.pink, '粉', 0xFFE93D82),
  ColorBucketInfo(ColorBucket.brown, '棕', 0xFF8B5E3C),
];

/// 提取结果：主色的 ARGB（未来做真色 swatch / 分组预览用）+ 归属的桶。
class DominantColor {
  const DominantColor(this.argb, this.bucket);

  final int argb;
  final int bucket;
}

class _Hsv {
  const _Hsv(this.h, this.s, this.v);

  /// 色相（度，0~360）、饱和度、明度（均 0~1）。
  final double h;
  final double s;
  final double v;
}

_Hsv _rgbToHsv(double r, double g, double b) {
  final max = math.max(r, math.max(g, b));
  final min = math.min(r, math.min(g, b));
  final delta = max - min;
  final s = max <= 0 ? 0.0 : delta / max;
  final v = max;
  if (delta <= 0) return _Hsv(0, s, v);
  double h;
  if (max == r) {
    h = 60 * ((g - b) / delta);
  } else if (max == g) {
    h = 60 * (2 + (b - r) / delta);
  } else {
    h = 60 * (4 + (r - g) / delta);
  }
  if (h < 0) h += 360;
  return _Hsv(h, s, v);
}

/// 单个像素的归类。纯函数，测试直接喂 HSV 值断言。
int bucketOfHsv(double hDeg, double s, double v) {
  if (s < 0.13 || v < 0.06) return ColorBucket.neutral;
  final h = hDeg % 360;
  if (h < 15 || h >= 345) return ColorBucket.red;
  if (h < 65) {
    // 暗橙黄 = 棕（深棕 / 褐色 / 古铜）
    return v < 0.45 ? ColorBucket.brown : ColorBucket.orange;
  }
  if (h < 165) return ColorBucket.green;
  if (h < 200) return ColorBucket.cyan;
  if (h < 260) return ColorBucket.blue;
  if (h < 310) return ColorBucket.purple;
  return ColorBucket.pink;
}

/// 对一张**未预乘 RGBA** 的小图算主色。像素按 4 字节 [R,G,B,A] 取，
/// 与字节序无关（直接按下标读，不用 Uint32List 视图）。
///
/// 关键口径：**背景不投票**。画库的图大多带大面积留白（透明底 / 白底），
/// 若让黑白灰像素和彩色像素一起投票，一张红底白边的人物立绘会被算成
/// 「黑白灰」，颜色筛选就废了 —— 所以直方图只收彩色像素；彩色占比
/// 低于 5%（线稿 / 单色素材）才整张归黑白灰。
DominantColor computeDominantColorFromPixels(Uint8List rgba) {
  final weights = Float64List(9);
  final sumR = Float64List(9);
  final sumG = Float64List(9);
  final sumB = Float64List(9);
  final count = Float64List(9);
  var neutralCount = 0;
  var coloredCount = 0;
  var neutralR = 0.0;
  var neutralG = 0.0;
  var neutralB = 0.0;

  for (var off = 0; off + 3 < rgba.length; off += 4) {
    if (rgba[off + 3] < 32) continue; // 近透明像素不参与
    final r = rgba[off] / 255;
    final g = rgba[off + 1] / 255;
    final b = rgba[off + 2] / 255;
    final hsv = _rgbToHsv(r, g, b);
    final bucket = bucketOfHsv(hsv.h, hsv.s, hsv.v);
    if (bucket == ColorBucket.neutral) {
      neutralCount++;
      neutralR += r;
      neutralG += g;
      neutralB += b;
      continue;
    }
    // 彩色像素按饱和度加权：避免大片淡色抢走主体色
    weights[bucket] += 1 + hsv.s * 2;
    sumR[bucket] += r;
    sumG[bucket] += g;
    sumB[bucket] += b;
    count[bucket] += 1;
    coloredCount++;
  }

  final total = neutralCount + coloredCount;
  // 彩色占比太低 → 整张就是黑白灰（线稿 / 素材），主色取中性像素的平均。
  if (coloredCount * 20 < total || coloredCount == 0) {
    if (neutralCount <= 0) {
      return const DominantColor(0xFF808080, ColorBucket.neutral);
    }
    final r = (neutralR / neutralCount).clamp(0.0, 1.0);
    final g = (neutralG / neutralCount).clamp(0.0, 1.0);
    final b = (neutralB / neutralCount).clamp(0.0, 1.0);
    final argb = 0xFF000000 |
        ((r * 255).round() << 16) |
        ((g * 255).round() << 8) |
        (b * 255).round();
    return DominantColor(argb, ColorBucket.neutral);
  }

  var winner = 0;
  var best = -1.0;
  for (var i = 0; i < 9; i++) {
    if (weights[i] > best) {
      best = weights[i];
      winner = i;
    }
  }
  final n = count[winner];
  final r = n <= 0 ? 0.5 : (sumR[winner] / n).clamp(0.0, 1.0);
  final g = n <= 0 ? 0.5 : (sumG[winner] / n).clamp(0.0, 1.0);
  final b = n <= 0 ? 0.5 : (sumB[winner] / n).clamp(0.0, 1.0);
  final argb = 0xFF000000 |
      ((r * 255).round() << 16) |
      ((g * 255).round() << 8) |
      (b * 255).round();
  return DominantColor(argb, winner);
}

/// 从文件算主色：把原图按 ~72px 等比降采样后走上面的纯函数。
/// 解不开（坏文件 / 不存在的路径）返回 null，调用方跳过该行。
Future<DominantColor?> computeDominantColorForFile(
  String path, {
  int sampleWidth = 72,
}) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    buffer = await ui.ImmutableBuffer.fromFilePath(path);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    codec = await descriptor.instantiateCodec(targetWidth: sampleWidth);
    final frame = await codec.getNextFrame();
    image = frame.image;
    final data = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (data == null) return null;
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    return computeDominantColorFromPixels(bytes);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

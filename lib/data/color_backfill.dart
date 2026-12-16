import 'package:sqflite/sqflite.dart' as sqflite;

import 'color_bucket.dart';

/// 主色调的**渐进补算**。
///
/// 颜色筛选的前提是每张图都有主色，但全库 2.5 万张一次算完要几分钟，
/// 所以走「有多少算多少、批间让路」的后台管线：
/// - 扫描完成后新入库的图排队补算；
/// - 应用启动时若还有欠账，低优先接着算；
/// - 解不开的图（坏文件）本轮跳过、下轮再试，不影响其余。
///
/// 全部在主 isolate 上做：小图解码本身走引擎的 IO 线程，
/// `Isolate.spawn` 反而要绕开 dart:ui 的坑，不值当。
class ColorBackfill {
  ColorBackfill._();

  static bool _running = false;

  /// 补算一批（[limit] 张）。返回**成功落行**的张数；0 表示没有可算的了
  /// （没有欠账，或欠账的文件全解不开 —— 两种情况都该停）。
  static Future<int> runBatch(sqflite.Database db, {int limit = 40}) async {
    if (_running) return 0;
    _running = true;
    try {
      final rows = await db.rawQuery(
        'SELECT i.id, i.path FROM images i '
        'WHERE NOT EXISTS (SELECT 1 FROM image_colors c WHERE c.image_id = i.id) '
        'LIMIT ?',
        [limit],
      );
      var done = 0;
      for (final row in rows) {
        final id = row['id'] as int;
        final path = row['path'] as String? ?? '';
        final color = await computeDominantColorForFile(path);
        if (color == null) continue;
        await db.insert(
          'image_colors',
          {
            'image_id': id,
            'argb': color.argb,
            'bucket': color.bucket,
            'computed_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
        );
        done++;
      }
      return done;
    } finally {
      _running = false;
    }
  }

  /// 把欠账全量补完，批间歇一口气（[gap]）让 UI 和别的解码任务先走。
  static Future<void> runAll(
    sqflite.Database db, {
    int batchSize = 40,
    Duration gap = const Duration(milliseconds: 80),
  }) async {
    while (true) {
      final done = await runBatch(db, limit: batchSize);
      if (done == 0) return;
      await Future<void>.delayed(gap);
    }
  }

  /// 还剩多少张没算颜色（设置页 / 筛选面板的小字用）。
  static Future<int> pendingCount(sqflite.Database db) async {
    final result = await db.rawQuery(
      'SELECT COUNT(*) c FROM images i '
      'WHERE NOT EXISTS (SELECT 1 FROM image_colors c2 WHERE c2.image_id = i.id)',
    );
    return sqflite.Sqflite.firstIntValue(result) ?? 0;
  }
}

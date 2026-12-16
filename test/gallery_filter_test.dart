import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/color_backfill.dart';
import 'package:lightcone_flutter/data/color_bucket.dart';
import 'package:lightcone_flutter/data/db.dart';
import 'package:lightcone_flutter/data/repository.dart';
import 'package:lightcone_flutter/data/schema.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Bing 式筛选的数据层：方向 / 分辨率档 / 主色调桶三个维度，
/// 以及补算管线往 `image_colors` 落行的行为。
///
/// 全部走 sqflite FFI（真实 SQLite）：筛选是纯 SQL，mock 了等于没测。
void main() {
  late Database db;
  late Repository repo;

  /// 建库 + 一张库 + 若干图。[size] 传 `null` 模拟「宽高未知」的老行。
  Future<int> addImage(
    String path, {
    int? width,
    int? height,
  }) async {
    final result = await db.insert('images', {
      'library_id': 1,
      'path': path,
      'filename': path.split('/').last,
        'extension': '.png',
        'width': ?width,
        'height': ?height,
      'file_size': 1000,
      'modified_at': 1,
      'indexed_at': 1,
    });
    return result;
  }

  /// 直接把颜色行塞进私有表（补算本身在后面的测试里单独验）。
  Future<void> setColor(int imageId, int bucket) => db.insert('image_colors', {
    'image_id': imageId,
    'argb': 0xFF0000FF,
    'bucket': bucket,
    'computed_at': 1,
  });

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 12,
      onCreate: (db, _) async {
        final batch = db.batch();
        for (final sql in kSchemaV12) {
          batch.execute(sql);
        }
        batch.execute(kMediaIdsTable);
        batch.execute(kIllustAiTable);
        batch.execute(kImageColorsTable);
        batch.execute(kImageColorsIndex);
        await batch.commit(noResult: true);
      },
    );
    addTearDown(db.close);
    await db.insert('libraries', {
      'path': '/tmp/lib',
      'name': 'test',
      'created_at': 1,
    });
    repo = Repository(LightConeDb.forTesting(db));

    // A 横图 / 大（4000×3000 = 12MP），蓝
    final a = await addImage('/tmp/a.png', width: 4000, height: 3000);
    await setColor(a, ColorBucket.blue);
    // B 竖图 / 大（3000×4000），没有颜色行
    await addImage('/tmp/b.png', width: 3000, height: 4000);
    // C 方图 / 中（1000×1000 = 1MP），红
    final c = await addImage('/tmp/c.png', width: 1000, height: 1000);
    await setColor(c, ColorBucket.red);
    // D 方图 / 小（500×500 = 0.25MP），蓝
    final d = await addImage('/tmp/d.png', width: 500, height: 500);
    await setColor(d, ColorBucket.blue);
    // E 宽高未知的老行，无颜色
    await addImage('/tmp/e.png');
  });

  Future<List<String>> pathsOf(Map<String, Object?> query) async =>
      (await repo.imagesPage(
        offset: 0,
        limit: 50,
        orientation: query['o'] as int? ?? 0,
        sizeBucket: query['s'] as int? ?? 0,
        colorBucket: query['c'] as int? ?? -1,
      )).map((r) => r.path).toList();

  group('imagesPage 的 Bing 式筛选', () {
    test('不传任何筛选 = 全部 5 张', () async {
      expect((await repo.imagesPage(offset: 0, limit: 50)).length, 5);
    });

    test('方向：横 / 竖 / 方各归各；未知宽高的行被排除', () async {
      expect(await pathsOf({'o': 2}), ['/tmp/a.png']);
      expect(await pathsOf({'o': 1}), ['/tmp/b.png']);
      // 方图有 C、D；E 无宽高，不出现
      expect(await pathsOf({'o': 3}), unorderedEquals(['/tmp/c.png', '/tmp/d.png']));
    });

    test('分辨率档位：小 / 中 / 大', () async {
      expect(await pathsOf({'s': 1}), ['/tmp/d.png']);
      expect(await pathsOf({'s': 2}), ['/tmp/c.png']);
      expect(await pathsOf({'s': 3}), unorderedEquals(['/tmp/a.png', '/tmp/b.png']));
    });

    test('颜色：只命中 image_colors 里已算的行', () async {
      expect(await pathsOf({'c': ColorBucket.blue}), unorderedEquals([
        '/tmp/a.png',
        '/tmp/d.png',
      ]));
      expect(await pathsOf({'c': ColorBucket.red}), ['/tmp/c.png']);
      // B / E 没颜色行，任何颜色筛选都不该带出它们
      expect(await pathsOf({'c': ColorBucket.green}), isEmpty);
    });

    test('维度可以叠加：方图 × 小图 × 蓝', () async {
      expect(await pathsOf({'o': 3, 's': 1, 'c': ColorBucket.blue}), [
        '/tmp/d.png',
      ]);
    });
  });

  group('ColorBackfill', () {
    // 真实的小 PNG（8×8 纯色），base64 内嵌 —— 补算要过真解码器。
    const redPng =
        'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEklEQVR4nGP4z8CAFWEXHbQSACj/P8Fu7N9hAAAAAElFTkSuQmCC';
    const bluePng =
        'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEElEQVR4nGNgYPiPAw0pCQCpcD/BFMrqcwAAAABJRU5ErkJggg==';
    const grayPng =
        'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAD0lEQVR4nGNowAEYhpYEAILzYAGc7g8kAAAAAElFTkSuQmCC';

    Future<String> writeTemp(String name, String base64) async {
      final dir = await Directory.systemTemp.createTemp('lc_color');
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(
        Uint8List.fromList(base64Decode(base64)),
      );
      return file.path;
    }

    test('真实小图能算出正确的桶；解不开的文件被跳过', () async {
      final redPath = await writeTemp('red.png', redPng);
      final bluePath = await writeTemp('blue.png', bluePng);
      final grayPath = await writeTemp('gray.png', grayPng);
      final redId = await addImage(redPath, width: 8, height: 8);
      final blueId = await addImage(bluePath, width: 8, height: 8);
      final grayId = await addImage(grayPath, width: 8, height: 8);
      await addImage('/tmp/missing.png', width: 8, height: 8); // 不存在

      final done = await ColorBackfill.runBatch(db);
      expect(done, 3, reason: '解不开的那张不计入本轮');

      Future<int?> bucketOf(int id) async => Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT bucket FROM image_colors WHERE image_id = ?',
          [id],
        ),
      );
      expect(await bucketOf(redId), ColorBucket.red);
      expect(await bucketOf(blueId), ColorBucket.blue);
      expect(await bucketOf(grayId), ColorBucket.neutral);

      // 不存在的文件留在欠账里，下轮再试，不炸。
      // 欠账 = 共享夹具里的 B、E（无颜色行）+ 这张不存在的 = 3 张。
      expect(await ColorBackfill.pendingCount(db), 3);
    });

    test('runAll 收敛：有欠账就一批批补到没有', () async {
      final redPath = await writeTemp('red2.png', redPng);
      await addImage(redPath, width: 8, height: 8);
      await addImage('/tmp/broken.png', width: 8, height: 8);

      // runAll 遇到「一批里全解不开」会自然停住，不无限循环。
      // 欠账 = 共享夹具的 B、E + 这张 broken = 3 张。
      await ColorBackfill.runAll(db, batchSize: 10);
      expect(await ColorBackfill.pendingCount(db), 3);
    });
  });
}

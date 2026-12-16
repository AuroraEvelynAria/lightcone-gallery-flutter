import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/db.dart';
import 'package:lightcone_flutter/data/models.dart';
import 'package:lightcone_flutter/data/organize.dart';
import 'package:lightcone_flutter/data/repository.dart';
import 'package:lightcone_flutter/data/schema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

MediaImageDto _img(int id, String name, String relativePath) => MediaImageDto(
  id: id,
  name: name,
  relativePath: relativePath,
  size: 1,
  modified: 1,
  width: 100,
  height: 100,
);

void main() {
  group('路径与命名', () {
    test('根目录 → 主存储相对路径', () {
      expect(
        rootedRelativePath('/storage/emulated/0/Pictures/pixez'),
        'Pictures/pixez',
      );
      expect(rootedRelativePath('/sdcard/Pictures/pixez/'), 'Pictures/pixez');
      expect(rootedRelativePath('/data/other'), isNull);
      expect(rootedRelativePath(''), isNull);
    });

    test('非法字符清理 / 截断 / 空名兜底', () {
      expect(sanitizeArtistFolderPart('A/B:C*?"<>|'), 'A_B_C______');
      expect(sanitizeArtistFolderPart('  normal name  '), 'normal name');
      expect(sanitizeArtistFolderPart('...'), 'artist');
      expect(sanitizeArtistFolderPart(''), 'artist');
      final long = String.fromCharCodes(List.filled(80, 0x4E2D));
      expect(sanitizeArtistFolderPart(long).runes.length, 60);
    });

    test('画师目录：复用已有 *_UID，缺 UID 跳过', () {
      expect(
        artistFolderFor(
          artistName: '改名后的画师',
          artistUid: '123',
          existingFolders: const ['OldName_123', '别的_456'],
        ),
        'OldName_123',
      );
      expect(
        artistFolderFor(
          artistName: 'Foo/Bar',
          artistUid: '42',
          existingFolders: const [],
        ),
        'Foo_Bar_42',
      );
      expect(
        artistFolderFor(
          artistName: '无UID',
          artistUid: '',
          existingFolders: const [],
        ),
        isNull,
      );
      expect(
        artistFolderFor(
          artistName: '',
          artistUid: '7',
          existingFolders: const [],
        ),
        'artist_7',
      );
    });
  });

  group('整理规划', () {
    test('只收根目录顶层 {pid}_p{n}；缺元数据跳过；复用已有目录', () {
      final rows = [
        _img(1, '100_p0.png', 'Pictures/pixez'),
        _img(2, '100_p1.png', 'Pictures/pixez'),
        _img(3, '200_p0.jpg', 'Pictures/pixez'),
        _img(4, '300_p0.png', 'Pictures/pixez'),
        _img(5, '400_p0.png', 'Pictures/pixez/OldA_1'),
        _img(6, 'README.txt', 'Pictures/pixez'),
        _img(7, '500_p0.png', 'Pictures/pixez'),
      ];
      final meta = <String, ({String? name, String? uid})>{
        '100': (name: '画师A', uid: '1'),
        '300': (name: '画师B', uid: null),
        '500': (name: '画师C', uid: '3'),
      };
      final plan = planOrganizeByArtist(
        rootPath: '/storage/emulated/0/Pictures/pixez',
        rows: rows,
        meta: meta,
      );
      expect(plan.rootRelative, 'Pictures/pixez');
      expect(plan.moves.map((m) => m.name).toList(), [
        '100_p0.png',
        '100_p1.png',
        '500_p0.png',
      ]);
      // 100 复用已有 OldA_1；500 生成 画师C_3；400 在子目录里不动。
      expect(plan.moves[0].folder, 'OldA_1');
      expect(plan.moves[1].folder, 'OldA_1');
      expect(plan.moves[2].folder, '画师C_3');
      expect(
        plan.moves[0].targetRelativePath,
        'Pictures/pixez/OldA_1/100_p0.png',
      );
      expect(plan.skipped.map((s) => s.name).toList(), [
        '200_p0.jpg',
        '300_p0.png',
      ]);
      expect(plan.skipped[0].reason, '缺元数据');
      expect(plan.skipped[1].reason, '缺画师 UID');
    });
  });

  group('数据库路径同步', () {
    late Database db;
    late Repository repo;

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
          batch.execute(kTagGroupMembersTable);
          batch.execute(kTagGroupMembersIndex);
          await batch.commit(noResult: true);
        },
      );
      addTearDown(db.close);
      repo = Repository(LightConeDb.forTesting(db));
    });

    test('applyMovedPaths：三条路径更新、收藏评分保留、冲突跳过', () async {
      await db.insert('libraries', {
        'id': 1,
        'path': r'/storage/emulated/0/Pictures/pixez',
        'name': 'pixez',
        'created_at': 1,
      });
      await db.insert('images', {
        'library_id': 1,
        'path': '/storage/emulated/0/Pictures/pixez/100_p0.png',
        'filename': '100_p0.png',
        'extension': '.png',
        'width': 100,
        'height': 100,
        'file_size': 1,
        'modified_at': 1,
        'indexed_at': 1,
        'is_favorite': 1,
        'rating': 4,
        'pid': '100',
      });
      await db.insert('artworks', {
        'pid': '100',
        'original_path': '/storage/emulated/0/Pictures/pixez/100_p0.png',
        'page': 0,
        'created_at': 1,
      });
      await db.insert('media_ids', {
        'path': '/storage/emulated/0/Pictures/pixez/100_p0.png',
        'media_id': 12345,
      });
      // 已有目标行：模拟冲突，必须跳过不覆盖。
      await db.insert('images', {
        'library_id': 1,
        'path': '/storage/emulated/0/Pictures/pixez/Other/200_p0.png',
        'filename': '200_p0.png',
        'extension': '.png',
        'width': 100,
        'height': 100,
        'file_size': 1,
        'modified_at': 1,
        'indexed_at': 1,
        'pid': '200',
      });

      const from = '/storage/emulated/0/Pictures/pixez/100_p0.png';
      const to = '/storage/emulated/0/Pictures/pixez/画师A_1/100_p0.png';
      final changed = await repo.applyMovedPaths([
        (from: from, to: to),
        (
          from: '/storage/emulated/0/Pictures/pixez/200_p0.png',
          to: '/storage/emulated/0/Pictures/pixez/Other/200_p0.png',
        ),
      ]);
      expect(changed, 1);

      final image = await db.query(
        'images',
        where: 'pid = ?',
        whereArgs: ['100'],
      );
      expect(image.single['path'], to);
      expect(image.single['is_favorite'], 1);
      expect(image.single['rating'], 4);

      final art = await db.query(
        'artworks',
        where: 'pid = ?',
        whereArgs: ['100'],
      );
      expect(art.single['original_path'], to);

      final media = await db.query('media_ids');
      expect(media.single['path'], to);
      expect(media.single['media_id'], 12345);
    });

    test('artistRefsForPids：取名字与 UID，空字段返回 null', () async {
      await db.insert('illust_meta', {
        'pid': '100',
        'title': 'x',
        'artist_uid': '42',
        'artist_name': 'A',
        'fetched_at': 1,
      });
      await db.insert('illust_meta', {
        'pid': '101',
        'title': 'y',
        'artist_uid': '',
        'artist_name': 'B',
        'fetched_at': 1,
      });
      final refs = await repo.artistRefsForPids(['100', '101', '999']);
      expect(refs['100'], (name: 'A', uid: '42'));
      expect(refs['101'], (name: 'B', uid: null));
      expect(refs.containsKey('999'), isFalse);
    });
  });
}

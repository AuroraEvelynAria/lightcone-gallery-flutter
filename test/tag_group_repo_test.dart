import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/db.dart';
import 'package:lightcone_flutter/data/repository.dart';
import 'package:lightcone_flutter/data/schema.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _openDb(String path) {
  return openDatabase(
    path,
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
}

/// 标签组的数据链路：同步 → 分类页聚合（pid 去重）→ 筛选展开 → 搜索命中。
///
/// 全部走 sqflite FFI 真 SQLite；标签聚合本身就是 SQL + 内存映射，
/// mock 了等于没测。
void main() {
  test('标签组：聚合计数、any/all 展开、三路搜索、幂等', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('lc-tag-groups-');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final db = await _openDb(p.join(dir.path, 'db.db'));
    addTearDown(db.close);
    final repo = Repository(LightConeDb.forTesting(db));
    await db.insert('libraries', {
      'id': 1,
      'path': r'D:\pixez',
      'name': 'pixez',
      'created_at': 1,
    });

    Future<void> addArtwork(String pid) => db.insert('artworks', {
      'pid': pid,
      'original_path': 'D:/pixez/${pid}_p0.png',
      'page': 0,
      'created_at': 1,
    });

    await addArtwork('100');
    await addArtwork('200');
    await addArtwork('300');
    for (final tag in ['Firefly', 'ホタル', 'pixivHalloweenEffect']) {
      await db.insert('illust_tags', {'pid': '100', 'tag': tag});
    }
    await db.insert('illust_tags', {'pid': '200', 'tag': 'ホタル(スターレイル)'});
    await db.insert('illust_tags', {
      'pid': '300',
      'tag': 'pixivHalloweenEffect',
    });

    final summaries = await repo.tagSummaries();
    final byName = {for (final row in summaries) row.name: row};

    final firefly = byName['流萤'];
    expect(firefly, isNotNull);
    expect(firefly!.isGroup, isTrue);
    // 100（Firefly + ホタル 同一个 PID）与 200（括号写法）：按 pid 去重 = 2。
    expect(firefly.count, 2);
    expect(firefly.aliases, containsAll(['Firefly', 'ホタル', 'ホタル(スターレイル)']));
    // 库里没有字面「流萤」标签时，别名列表不应凭空造一个。
    expect(firefly.aliases, isNot(contains('流萤')));

    final loose = byName['pixivHalloweenEffect'];
    expect(loose, isNotNull);
    expect(loose!.isGroup, isFalse);
    expect(loose.count, 2);

    // any：单个原标签展开成组内全部写法。
    final anyHits = await repo.artworksPage(
      tags: ['Firefly'],
      tagsMatchAny: true,
      offset: 0,
      limit: 20,
    );
    expect(anyHits.map((row) => row.pid).toSet(), {'100', '200'});

    // all：组间 AND、组内 OR —— 100 同时有流萤组和长尾标签。
    final allHits = await repo.artworksPage(
      tags: ['Firefly', 'pixivHalloweenEffect'],
      offset: 0,
      limit: 20,
    );
    expect(allHits.map((row) => row.pid).toList(), ['100']);

    // 中文 / 英文 / 日文任一写法都能搜到组。
    for (final query in ['流萤', 'firefly', 'ホタル']) {
      final groups = await repo.searchTagGroups(query);
      expect(groups, isNotEmpty, reason: query);
      expect(groups.first.name, '流萤', reason: query);
      expect(groups.first.count, 2, reason: query);
    }

    // 幂等：再同步一次结果不变。
    await repo.ensureTagGroupMembers();
    final again = await repo.tagSummaries();
    expect(again.firstWhere((row) => row.name == '流萤').count, 2);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/db.dart';
import 'package:lightcone_flutter/data/repository.dart';
import 'package:lightcone_flutter/data/schema.dart';
import 'package:lightcone_flutter/state/app_settings.dart';
import 'package:lightcone_flutter/state/app_state.dart';
import 'package:lightcone_flutter/ui/artwork_detail_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 桌面详情页的 Esc：没有物理返回键，键盘退出是基本盘
/// （曾经只在检视器有，详情页只能点返回箭头）。
void main() {
  if (!Platform.isWindows) return;

  late Database db;
  late Repository repo;
  late AppState state;
  late File png;

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // 1×1 PNG：详情页长图会真的解码它，别让 Image.file 报异步错误。
    final dir = Directory.systemTemp.createTempSync('lc-detail-esc-');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    png = File('${dir.path}${Platform.pathSeparator}111_p0.png');
    png.writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
        'AAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
    );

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
        await batch.commit(noResult: true);
      },
    );
    addTearDown(db.close);
    await db.insert('libraries', {
      'path': r'C:\pixez',
      'name': 'test',
      'created_at': 1,
    });
    for (var page = 0; page < 2; page++) {
      await db.insert('artworks', {
        'pid': '111',
        'original_path': png.path,
        'page': page,
        'created_at': 1,
        'artist_uid': '42',
        'width': 1,
        'height': 1,
      });
    }
    await db.insert('images', {
      'library_id': 1,
      'path': png.path,
      'filename': '111_p0.png',
      'extension': '.png',
      'width': 1,
      'height': 1,
      'file_size': 70,
      'modified_at': 1,
      'indexed_at': 1,
      'pid': '111',
      'is_favorite': 1,
    });
    await db.insert('illust_meta', {
      'pid': '111',
      'title': '星夜下的鲸鱼娘',
      'artist_uid': '42',
      'artist_name': 'AuroraAria',
      'page_count': 2,
      'fetched_at': 1,
    });
    repo = Repository(LightConeDb.forTesting(db));
    state = AppState(repo);
  });

  testWidgets('Esc 退出详情页，回到上一页', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppSettingsScope(
          settings: AppSettings(repo),
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(child: Text('home')),
              floatingActionButton: FloatingActionButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ArtworkDetailScreen(state: state, pid: '111'),
                  ),
                ),
                child: const Icon(Icons.open_in_new),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.open_in_new));
    // 详情页在 initState 里异步查库：runAsync 让 FFI 查询真跑完。
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    // MaterialPageRoute 有 300ms 进场过渡：runAsync 的真实延时只等数据，
    // 动画时钟要靠 pump 推进，播完再断言。
    await tester.pumpAndSettle();

    // 详情页已就位：标题进顶栏，home 被盖住。
    expect(find.text('星夜下的鲸鱼娘'), findsWidgets);
    expect(find.text('home'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('home'), findsOneWidget);
    expect(find.text('星夜下的鲸鱼娘'), findsNothing);
  });
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/color_bucket.dart';
import 'package:lightcone_flutter/data/db.dart';
import 'package:lightcone_flutter/data/repository.dart';
import 'package:lightcone_flutter/data/schema.dart';
import 'package:lightcone_flutter/state/app_settings.dart';
import 'package:lightcone_flutter/state/app_state.dart';
import 'package:lightcone_flutter/ui/artwork_card.dart';
import 'package:lightcone_flutter/ui/gallery_screen.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 图库的 Bing 式筛选面板（真屏）：chip 摘要、三个维度的联动、清除。
///
/// 数据走 sqflite FFI 真 I/O —— 筛选是纯 SQL，mock 了等于没测。
/// 首屏加载必须放在 `tester.runAsync` 里，否则 fake-async 收不到
/// 后台 isolate 的结果，`pumpAndSettle` 会一直转圈。
void main() {
  if (!Platform.isWindows) return;

  late Database db;
  late Repository repo;
  late AppState state;

  Future<int> addImage(String path, {int? width, int? height}) =>
      db.insert('images', {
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
    state = AppState(repo);

    // 三张封面：横大蓝 / 竖大无色 / 方小蓝
    final landscape = await addImage('/tmp/land.png', width: 4000, height: 3000);
    await addImage('/tmp/port.png', width: 3000, height: 4000);
    final square = await addImage('/tmp/sq.png', width: 600, height: 600);
    for (final entry in {
      landscape: ColorBucket.blue,
      square: ColorBucket.blue,
    }.entries) {
      await db.insert('image_colors', {
        'image_id': entry.key,
        'argb': 0xFF0000FF,
        'bucket': entry.value,
        'computed_at': 1,
      });
    }
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: AppSettingsScope(
            settings: AppSettings(repo),
            child: Scaffold(body: GalleryScreen(state: state)),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    await tester.pump();
  }

  testWidgets('筛选面板：选「横」→ 只剩横图，chip 显示摘要', (tester) async {
    await pump(tester);
    expect(find.byType(ArtworkCard), findsNWidgets(3));

    await tester.tap(find.widgetWithText(FilterChip, '筛选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('方向'), findsOneWidget, reason: '桌面弹出居中对话框');

    await tester.tap(find.text('横'));
    await tester.tap(find.text('完成'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    await tester.pump();

    expect(find.text('横图'), findsOneWidget, reason: 'chip 显示激活摘要');
    expect(find.byType(ArtworkCard), findsOneWidget, reason: '只剩横图那一张');
  });

  testWidgets('颜色 swatch：选「蓝」→ 两张蓝的都在，竖图（无色）被排除', (tester) async {
    await pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, '筛选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // 面板里的「蓝」swatch（图库里同名文字可能撞车，swatch 用 tooltip 点）
    await tester.tap(find.byTooltip('蓝'));
    await tester.tap(find.text('完成'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    await tester.pump();

    expect(find.text('蓝'), findsOneWidget, reason: 'chip 摘要带上颜色');
    expect(find.byType(ArtworkCard), findsNWidgets(2), reason: '竖图没有颜色行，被排除');
  });

  testWidgets('清除筛选：摘要消失，回到全部', (tester) async {
    await pump(tester);
    await tester.tap(find.widgetWithText(FilterChip, '筛选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    await tester.tap(find.text('竖'));
    await tester.tap(find.text('完成'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    await tester.pump();
    expect(find.widgetWithText(FilterChip, '竖图'), findsOneWidget);

    // 再开面板 → 清除 → 完成
    await tester.tap(find.widgetWithText(FilterChip, '竖图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('清除筛选'));
    await tester.tap(find.text('完成'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await tester.pump();
    await tester.pump();

    expect(find.widgetWithText(FilterChip, '筛选'), findsOneWidget, reason: '无激活条件时摘要退回「筛选」');
    expect(find.byType(ArtworkCard), findsNWidgets(3));
  });
}

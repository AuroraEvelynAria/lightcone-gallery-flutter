import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/db.dart';
import 'package:lightcone_flutter/data/repository.dart';
import 'package:lightcone_flutter/data/schema.dart';
import 'package:lightcone_flutter/state/app_settings.dart';
import 'package:lightcone_flutter/ui/glass_surface.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('玻璃开：BackdropFilter + tint 叠在内容上', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassSurface(
            enabled: true,
            blurOverride: true,
            borderRadius: BorderRadius.circular(14),
            child: const Text('内容'),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.text('内容'), findsOneWidget);
  });

  testWidgets('玻璃关 / 桌面降级：无 BackdropFilter，仍有面板底', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassSurface(
            enabled: true,
            blurOverride: false,
            child: const Text('内容'),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('内容'), findsOneWidget);
  });

  test('mobile_glass 默认开，写入 0 后为关', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final db = await openDatabase(
      inMemoryDatabasePath,
      version: 12,
      onCreate: (db, _) async {
        for (final sql in kSchemaV12) {
          await db.execute(sql);
        }
      },
    );
    addTearDown(db.close);
    final repo = Repository(LightConeDb.forTesting(db));
    final settings = AppSettings(repo);

    await settings.load();
    expect(settings.glassEffect, isTrue); // 没存过 = 默认开

    await settings.setGlassEffect(false);
    expect(settings.glassEffect, isFalse);
    expect(await repo.setting('mobile_glass'), '0');

    await settings.load(); // 重新读库仍是关
    expect(settings.glassEffect, isFalse);
  });
}

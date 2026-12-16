import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/tag_zh.dart';
import 'package:lightcone_flutter/ui/tag_chip.dart';

void main() {
  group('标签中文映射', () {
    test('流萤的三种写法都归到「流萤」', () {
      for (final tag in ['Firefly', 'firefly', 'ホタル', 'ホタル(スターレイル)']) {
        expect(tagZh(tag), '流萤', reason: tag);
      }
    });

    test('带收藏数后缀/括号后缀也能命中基础标签', () {
      expect(tagZh('ホタル(スターレイル)1000users入り'), '流萤');
      expect(tagZh('崩壊:スターレイル10000users入り'), '崩坏：星穹铁道');
    });

    test('蛍(原神) 是荧，不是流萤', () {
      expect(tagZh('蛍(原神)'), '荧');
      expect(tagZh('蛍'), isNull); // 单独「蛍」可能是萤火虫，不硬猜
    });

    test('作品名与常见属性', () {
      expect(tagZh('WutheringWaves'), '鸣潮');
      expect(tagZh('鳴潮'), '鸣潮');
      expect(tagZh('メイド'), '女仆');
      expect(tagZh('水着'), '泳装');
      expect(tagZh('三月なのか'), '三月七');
    });

    test('未知标签/同形中文不返回（不显示无意义小字）', () {
      expect(tagZh('完全に未知のタグ'), isNull);
      expect(tagZhForDisplay('流萤'), isNull);
      expect(tagZhForDisplay('裸足'), isNull);
      expect(tagZhForDisplay('Firefly'), '流萤');
    });
  });

  testWidgets('标签 chip：原标签 + 中文小字；无译名时只有一行', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Wrap(
            children: [
              TagChip(tag: 'Firefly'),
              TagChip(tag: '完全に未知のタグ'),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Firefly'), findsOneWidget);
    expect(find.text('流萤'), findsOneWidget);
    expect(find.text('完全に未知のタグ'), findsOneWidget);
  });
}

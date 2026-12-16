import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/data/tag_groups.dart';

/// 标签组数据本身的完整性：别名不跨组、归一化正确、不误伤假朋友。
void main() {
  test('组数据：每个组有名字和至少一个别名，别名不跨组重复', () {
    final seen = <String, String>{};
    for (final group in kTagGroups) {
      expect(group.name.trim(), isNotEmpty);
      expect(group.aliases, isNotEmpty);
      for (final alias in group.aliases) {
        final key = alias.trim().toLowerCase();
        if (key.isEmpty) continue;
        final previous = seen[key];
        expect(
          previous == null || previous == group.name,
          isTrue,
          reason: '$alias 同时属于「$previous」和「${group.name}」',
        );
        seen[key] = group.name;
      }
    }
  });

  test('流萤：中/日/英写法都归到一组，组名自身也能命中', () {
    for (final tag in [
      'Firefly',
      'firefly',
      'FireflyHSR',
      'ホタル',
      'ホタル(スターレイル)',
      'ホタル(崩壊スターレイル)',
      '流萤',
    ]) {
      expect(tagGroupNameOf(tag), '流萤', reason: tag);
    }
    final aliases = tagAliasesOf('Firefly');
    final lowerAliases = aliases.map((a) => a.toLowerCase()).toSet();
    expect(lowerAliases, containsAll(['firefly', 'ホタル', '流萤']));
  });

  test('中文规范标签直接命中（流萤/鸣潮/原神/崩坏星穹铁道）', () {
    expect(tagGroupNameOf('流萤'), '流萤');
    expect(tagGroupNameOf('鸣潮'), '鸣潮');
    expect(tagGroupNameOf('鳴潮'), '鸣潮');
    expect(tagGroupNameOf('原神'), '原神');
    expect(tagGroupNameOf('崩坏星穹铁道'), '崩坏：星穹铁道');
    expect(tagGroupNameOf('崩壊スターレイル'), '崩坏：星穹铁道');
  });

  test('归一化：大小写、收藏数后缀、括号/引号后缀', () {
    expect(tagGroupNameOf('ホタル(スターレイル)1000users入り'), '流萤');
    expect(tagGroupNameOf('崩壊:スターレイル10000users入り'), '崩坏：星穹铁道');
    expect(tagGroupNameOf('ホタル「春の贈り物」'), '流萤');
    expect(tagGroupNameOf('  FIREFLY  '), '流萤');
  });

  test('假朋友：蛍(原神) 是荧，裸蛍 不硬猜', () {
    expect(tagGroupNameOf('蛍(原神)'), '荧');
    expect(tagGroupNameOf('蛍'), isNull);
  });

  test('未归组长尾返回 null / 只返回自身', () {
    expect(tagGroupNameOf('pixivHalloweenEffect'), isNull);
    expect(tagAliasesOf('pixivHalloweenEffect'), ['pixivHalloweenEffect']);
  });

  test('展示别名去重：大小写变体只保留一个代表', () {
    final aliases = dedupeTagAliases([
      'WutheringWaves',
      'Wutheringwaves',
      'wutheringwaves',
      '鳴潮',
    ]);
    final waveAliases = aliases
        .where((a) => a.toLowerCase() == 'wutheringwaves')
        .toList();
    expect(waveAliases, hasLength(1));
    expect(waveAliases.single, 'WutheringWaves');
    expect(aliases, contains('鳴潮'));
  });

  test('展示别名：去收藏数后缀、折叠大小写、排除组名', () {
    final display = displayTagAliases([
      '流萤',
      'Firefly',
      'firefly',
      'ホタル',
      'ホタル100users入り',
    ], '流萤');
    expect(display, contains('Firefly'));
    expect(display.where((a) => a.toLowerCase() == 'firefly'), hasLength(1));
    expect(display, contains('ホタル'));
    expect(display.where((a) => a.contains('users入り')), isEmpty);
    expect(display, isNot(contains('流萤')));
  });
}

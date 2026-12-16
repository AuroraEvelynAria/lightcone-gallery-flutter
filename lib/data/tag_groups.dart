/// 标签组数据与匹配（由原 tag_zh 映射升级而来）。
///
/// 一个中文规范名 + 若干等价写法；分类页/搜索/筛选都围绕组工作。
/// 组数据是编译期常量，改表要把 [kTagGroupsVersion] +1。
library;

const Map<String, String> _kAliasToZh = <String, String>{
  // ---------------------------------------------------------------- 作品
  'wutheringwaves': '鸣潮',
  '鳴潮': '鸣潮',
  '崩壊スターレイル': '崩坏：星穹铁道',
  '崩壊:スターレイル': '崩坏：星穹铁道',
  'honkaistarrail': '崩坏：星穹铁道',
  'honkai: star rail': '崩坏：星穹铁道',
  'honkai star rail': '崩坏：星穹铁道',
  'arknights': '明日方舟',
  'アークナイツ': '明日方舟',
  'arknightsendfield': '明日方舟：终末地',
  'アークナイツ:エンドフィールド': '明日方舟：终末地',
  'bluearchive': '蔚蓝档案',
  'ブルーアーカイブ': '蔚蓝档案',
  'azurlane': '碧蓝航线',
  'アズールレーン': '碧蓝航线',
  'genshinimpact': '原神',
  'genshin impact': '原神',
  'fate/grandorder': 'Fate/Grand Order',
  'fate grand order': 'Fate/Grand Order',
  'fgo': 'Fate/Grand Order',
  'touhou': '东方 Project',
  '東方project': '东方 Project',
  'bocchi the rock': '孤独摇滚',
  'ぼっち・ざ・ろっく': '孤独摇滚',
  'spy x family': '间谍过家家',
  'スパイファミリー': '间谍过家家',
  'お兄ちゃんはおしまい': '别当欧尼酱了',
  'お兄ちゃんはおしまい!': '别当欧尼酱了',
  'おにまい': '别当欧尼酱了',
  '葬送のフリーレン': '葬送的芙莉莲',
  'frieren': '葬送的芙莉莲',
  '薬屋のひとりごと': '药屋少女的呢喃',
  'vocaloid': 'VOCALOID',
  'ボカロ': 'VOCALOID',
  '初音ミク': '初音未来',
  'hatsune miku': '初音未来',
  '鏡音リン': '镜音铃',
  'kagamine rin': '镜音铃',
  '鏡音レン': '镜音连',
  'kagamine len': '镜音连',
  '巡音ルカ': '巡音流歌',
  'megurine luka': '巡音流歌',

  // ------------------------------------------------------- 星穹铁道角色
  'firefly': '流萤',
  'fireflyhsr': '流萤',
  'ホタル': '流萤',
  'ホタル(スターレイル)': '流萤',
  'ホタル(崩壊スターレイル)': '流萤',
  'robin': '知更鸟',
  'ロビン': '知更鸟',
  'ロビン(スターレイル)': '知更鸟',
  'sparkle': '花火',
  'ハナビ': '花火',
  'ハナビ(スターレイル)': '花火',
  'kafka': '卡芙卡',
  'カフカ': '卡芙卡',
  'silver wolf': '银狼',
  'silverwolf': '银狼',
  '銀狼': '银狼',
  'acheron': '黄泉',
  'blade': '刃',
  'jingliu': '镜流',
  '鏡流': '镜流',
  'dan heng': '丹恒',
  'danheng': '丹恒',
  'imbibitor lunae': '饮月',
  '飲月': '饮月',
  'march 7th': '三月七',
  'march7th': '三月七',
  '三月なのか': '三月七',
  'fu xuan': '符玄',
  'fuxuan': '符玄',
  'jing yuan': '景元',
  'jingyuan': '景元',
  'luocha': '罗刹',
  '羅刹': '罗刹',
  'huohuo': '藿藿',
  'topaz': '托帕',
  'トパーズ': '托帕',
  'aventurine': '砂金',
  'アベンチュリン': '砂金',
  'jade': '翡翠',
  'ジェイド': '翡翠',
  'feixiao': '飞霄',
  '飛霄': '飞霄',
  'yunli': '云璃',
  '雲璃': '云璃',
  'jiaoqiu': '椒丘',
  'moze': '貊泽',
  'モーゼ': '貊泽',
  'lingsha': '灵砂',
  '霊砂': '灵砂',
  'sunday': '星期日',
  'サンデー': '星期日',
  'fugue': '忘归人',
  '帰忘の流離人': '忘归人',
  'the herta': '大黑塔',
  '黒塔': '大黑塔',
  'aglaea': '阿格莱雅',
  'アグライア': '阿格莱雅',
  'tribbie': '缇宝',
  'トリビー': '缇宝',
  'mydei': '万敌',
  'castorice': '遐蝶',
  'キャストリス': '遐蝶',
  'phainon': '白厄',
  'ファイノン': '白厄',
  'cipher': '赛飞儿',
  'サイファー': '赛飞儿',
  'hyacine': '风堇',
  'ヒアシンス': '风堇',

  // ----------------------------------------------------------- 原神角色
  'paimon': '派蒙',
  'パイモン': '派蒙',
  'raiden shogun': '雷电将军',
  '雷電将軍': '雷电将军',
  'venti': '温迪',
  'ウェンティ': '温迪',
  'zhongli': '钟离',
  '鍾離': '钟离',
  'nahida': '纳西妲',
  'ナヒーダ': '纳西妲',
  'furina': '芙宁娜',
  'フリーナ': '芙宁娜',
  'kamisato ayaka': '神里绫华',
  '神里綾華': '神里绫华',
  'kaedehara kazuha': '枫原万叶',
  '楓原万葉': '枫原万叶',
  'yoimiya': '宵宫',
  '宵宮': '宵宫',
  'sangonomiya kokomi': '珊瑚宫心海',
  '珊瑚宮心海': '珊瑚宫心海',
  'shenhe': '申鹤',
  '申鶴': '申鹤',
  'yelan': '夜兰',
  '夜蘭': '夜兰',
  'nilou': '妮露',
  'ニィロウ': '妮露',
  'cyno': '赛诺',
  'セノ': '赛诺',
  'tighnari': '提纳里',
  'ティナリ': '提纳里',
  'alhaitham': '艾尔海森',
  'アルハイゼン': '艾尔海森',
  'dehya': '迪希雅',
  'ディシア': '迪希雅',
  'neuvillette': '那维莱特',
  'ヌヴィレット': '那维莱特',
  'wriothesley': '莱欧斯利',
  'リオセスリ': '莱欧斯利',
  'navia': '娜维娅',
  'ナヴィア': '娜维娅',
  'clorinde': '克洛琳德',
  'クロリンデ': '克洛琳德',
  'mavuika': '玛薇卡',
  'マヴィカ': '玛薇卡',
  'citlali': '茜特菈莉',
  'シトラリ': '茜特菈莉',
  '蛍(原神)': '荧',

  // --------------------------------------------------------- 明日方舟角色
  'amiya': '阿米娅',
  'アーミヤ': '阿米娅',
  'チェン': '陈',
  'exusiai': '能天使',
  'エクシア': '能天使',
  'texas': '德克萨斯',
  'テキサス': '德克萨斯',
  'lappland': '拉普兰德',
  'ラップランド': '拉普兰德',
  'silverash': '银灰',
  'シルバーアッシュ': '银灰',
  'skadi': '斯卡蒂',
  'スカジ': '斯卡蒂',
  'specter': '幽灵鲨',
  'スペクター': '幽灵鲨',
  'ifrit': '伊芙利特',
  'イフリート': '伊芙利特',
  'eyjafjalla': '艾雅法拉',
  'エイヤフィヤトラ': '艾雅法拉',
  'surtr': '史尔特尔',
  'スルト': '史尔特尔',
  "kal'tsit": '凯尔希',
  'ケルシー': '凯尔希',
  'rosmontis': '迷迭香',
  'ロスモンティス': '迷迭香',
  'mudrock': '泥岩',
  'マドロック': '泥岩',
  'thorns': '棘刺',
  'ソーンズ': '棘刺',
  'nearl': '临光',
  'ニアール': '临光',
  '濁心スカジ': '浊心斯卡蒂',
  '沈黙のテキサス': '缄默德克萨斯',

  // --------------------------------------------------------- 蔚蓝档案角色
  'shiroko': '白子',
  'シロコ': '白子',
  'hoshino': '星野',
  'ホシノ': '星野',
  'aru': '阿露',
  'アル': '阿露',
  'yuuka': '优香',
  'ユウカ': '优香',
  'hina': '日奈',
  'ヒナ': '日奈',
  'aris': '爱丽丝',
  'アリス': '爱丽丝',
  'koharu': '小春',
  'コハル': '小春',
  'azusa': '梓',
  'アズサ': '梓',
  'mika': '未花',
  'ミカ': '未花',
  'seia': '圣娅',
  'セイア': '圣娅',
  'wakamo': '若藻',
  'ワカモ': '若藻',
  'toki': '时',
  'トキ': '时',
  'miyako': '宫子',
  'ミヤコ': '宫子',

  // ----------------------------------------------------------- 鸣潮角色
  'cartethyia': '卡提希娅',
  'カルテジア': '卡提希娅',
  'denia': '达妮娅',
  'ダーニャ': '达妮娅',
  'changli': '长离',
  '長離': '长离',
  'carlotta': '珂莱塔',
  'カルロッタ': '珂莱塔',
  'phoebe': '菲比',
  'フィービー': '菲比',
  'zani': '赞妮',
  'ザニー': '赞妮',
  'cantarella': '坎特蕾拉',
  'カンタレラ': '坎特蕾拉',
  'lupa': '露帕',
  'ルパ': '露帕',

  // ------------------------------------------------------------- 常见属性
  '女の子': '女孩',
  'オリジナル': '原创',
  '創作': '创作',
  '風景': '风景',
  '水着': '泳装',
  'セーラー服': '水手服',
  '白タイツ': '白裤袜',
  '黒タイツ': '黑裤袜',
  'ぱんつ': '内裤',
  'スカート': '裙子',
  'ニーソ': '过膝袜',
  '獣耳': '兽耳',
  'ツインテール': '双马尾',
  'ポニーテール': '马尾',
  '金髪': '金发',
  '銀髪': '银发',
  '黒髪': '黑发',
  '白髪': '白发',
  'ロリ': '萝莉',
  '貧乳': '贫乳',
  'サキュバス': '魅魔',
  'メイド': '女仆',
  '着物': '和服',
  '女子高生': '女高中生',
  '笑顔': '笑容',
  '泣き': '哭泣',
  '寝顔': '睡颜',
  '横顔': '侧脸',
  '後ろ姿': '背影',
  '見上げる': '仰望',
  '手を繋ぐ': '牵手',
  '抱きしめる': '拥抱',
  'キス': '接吻',
  '魅惑のふともも': '魅惑的大腿',
  '尻神様': '尻神',
  '足裏': '足底',
  'ソックス足裏': '袜底',
  'すじ': '筋',
  'くぱぁ': '掰开',
  '極上の乳': '极品美乳',
  'AIイラスト': 'AI 插画',
  'ai': 'AI',
};

const Map<String, List<String>> _kExtraAliases = <String, List<String>>{
  // 中文写法不一定等于规范名：库里 444 张用的是无冒号的「崩坏星穹铁道」。
  '崩坏：星穹铁道': ['崩坏星穹铁道', '崩壊星穹鐵道'],
  // 高频标签里只出现日文写法、原表没有中文映射的两个角色。
  '绪山真寻': ['緒山まひろ'],
  '绪山美波里': ['緒山みはり'],
};

/// 标签组：一个中文规范名 + 所有等价写法（含规范名自身）。
///
/// 分类页只显示组名，点它筛组内全部写法；搜索任一写法都能命中。
class TagGroup {
  const TagGroup(this.name, this.aliases);

  /// 规范名，中文优先；没有中文时就是原文。
  final String name;

  /// 等价写法。包含 [name] 自身（若组名本身也是库内标签）。
  final List<String> aliases;
}

/// 组表版本：改动 [kTagGroups] 后 +1，启动时据此重建 members。
const int kTagGroupsVersion = 1;

/// 全部标签组（构建时按中文值自动分组）。
final List<TagGroup> kTagGroups = _buildGroups();

/// 归一化别名（小写精确匹配）→ 组名。
final Map<String, String> _aliasIndex = _buildAliasIndex(kTagGroups);

/// 组名 → 组。
final Map<String, TagGroup> _groupByName = {
  for (final group in kTagGroups) group.name: group,
};

List<TagGroup> _buildGroups() {
  final byName = <String, List<String>>{};
  _kAliasToZh.forEach((alias, zh) {
    byName.putIfAbsent(zh, () => <String>[]).add(alias);
  });
  _kExtraAliases.forEach((name, extra) {
    byName.putIfAbsent(name, () => <String>[]).addAll(extra);
  });

  final seen = <String, String>{};
  final groups = <TagGroup>[];
  for (final entry in byName.entries) {
    final name = entry.key;
    // 组名自身也要能命中：中文标签（流萤/鸣潮）不一定出现在原表 key 里。
    final aliases = <String>{...entry.value, name}.toList(growable: false);
    for (final alias in aliases) {
      final key = alias.trim().toLowerCase();
      if (key.isEmpty) continue;
      final prev = seen[key];
      if (prev != null && prev != name) {
        throw StateError('标签别名冲突：$alias 同时属于「$prev」和「$name」');
      }
      seen[key] = name;
    }
    groups.add(TagGroup(name, aliases));
  }
  return groups;
}

Map<String, String> _buildAliasIndex(List<TagGroup> groups) {
  final index = <String, String>{};
  for (final group in groups) {
    for (final alias in group.aliases) {
      final key = alias.trim().toLowerCase();
      if (key.isNotEmpty) index[key] = group.name;
    }
  }
  return index;
}

/// 标签 → 组名；未归组返回 null。
///
/// 匹配顺序：完整标签 → 去「1000users入り」后缀 → 去括号/引号后缀。
/// `蛍(原神)` 只能精确命中「荧」，裸 `蛍` 不会误归到流萤。
String? tagGroupNameOf(String raw) {
  final tag = raw.trim().toLowerCase();
  if (tag.isEmpty) return null;

  var hit = _aliasIndex[tag];
  if (hit != null) return hit;

  final noUsers = tag.replaceFirst(RegExp(r'\d+\s*users入り$'), '').trim();
  if (noUsers != tag) {
    hit = _aliasIndex[noUsers];
    if (hit != null) return hit;
  }

  final noBracket = noUsers.replaceFirst(RegExp(r'[(（「【].*$'), '').trim();
  if (noBracket != noUsers) {
    hit = _aliasIndex[noBracket];
    if (hit != null) return hit;
  }

  final compact = noBracket.replaceAll(RegExp(r'\s+'), '');
  return _aliasIndex[compact];
}

/// 标签所属组的全部写法；未归组只返回自己。
List<String> tagAliasesOf(String raw) {
  final name = tagGroupNameOf(raw);
  if (name == null) return <String>[raw];
  return _groupByName[name]?.aliases ?? <String>[raw];
}

/// 标签所属组的规范名；未归组返回 null。
String? tagCanonicalNameOf(String raw) => tagGroupNameOf(raw);

/// 别名去重（大小写不同的写法只保留一个代表）。
///
/// `WutheringWaves` / `Wutheringwaves` / `wutheringwaves` 是同一个标签的
/// 三种输入法产物，列表里并排显示只会碍眼；筛选仍用 `lower(tag)` 匹配，
/// 保留一个代表不影响命中范围。
List<String> dedupeTagAliases(Iterable<String> aliases) {
  final byKey = <String, String>{};
  for (final alias in aliases) {
    final key = alias.trim().toLowerCase();
    if (key.isEmpty) continue;
    final existing = byKey[key];
    if (existing == null) {
      byKey[key] = alias;
      continue;
    }
    final existingLower = existing == existing.toLowerCase();
    final aliasLower = alias == alias.toLowerCase();
    if (existingLower && !aliasLower) {
      byKey[key] = alias;
    } else if (existingLower == aliasLower && alias.length < existing.length) {
      byKey[key] = alias;
    }
  }
  final result = byKey.values.toList();
  result.sort((a, b) {
    final aLower = a == a.toLowerCase();
    final bLower = b == b.toLowerCase();
    if (aLower != bLower) return aLower ? 1 : -1;
    final byLength = a.length.compareTo(b.length);
    return byLength != 0 ? byLength : a.compareTo(b);
  });
  return result;
}

/// 副标题展示用：去掉收藏数后缀、折叠大小写变体、排除组名自身。
///
/// 筛选不能直接用这个列表（`鳴潮100users入り` 是真实标签，去掉后缀会漏筛），
/// 所以它只负责「看起来像什么」，数据层仍保留全部原标签。
List<String> displayTagAliases(Iterable<String> aliases, String groupName) {
  final excluded = <String>{groupName.trim().toLowerCase()};
  final picked = <String, String>{};
  for (final alias in aliases) {
    final display = alias.replaceFirst(RegExp(r'\d+\s*users入り$'), '').trim();
    final key = display.toLowerCase();
    if (key.isEmpty || excluded.contains(key)) continue;
    final existing = picked[key];
    if (existing == null) {
      picked[key] = display;
      continue;
    }
    final existingLower = existing == existing.toLowerCase();
    final displayLower = display == display.toLowerCase();
    if (existingLower && !displayLower) {
      picked[key] = display;
    } else if (existingLower == displayLower &&
        display.length < existing.length) {
      picked[key] = display;
    }
  }
  final result = picked.values.toList();
  result.sort((a, b) {
    final aLower = a == a.toLowerCase();
    final bLower = b == b.toLowerCase();
    if (aLower != bLower) return aLower ? 1 : -1;
    final byLength = a.length.compareTo(b.length);
    return byLength != 0 ? byLength : a.compareTo(b);
  });
  return result;
}

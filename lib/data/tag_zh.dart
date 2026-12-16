import 'tag_groups.dart';

/// 标签中文的兼容层。
///
/// 数据源已经升级为 [kTagGroups]（`tag_groups.dart`）：一个中文规范名 +
/// 所有等价写法。这里保留原来的两个查询入口，详情页 `TagChip` 与分类页
/// 小字不用改调用。
///
/// 与旧版的区别：以前只是「显示翻译」，点击仍按原标签筛；现在标签同时属于
/// 一个组，筛选/搜索会展开组内所有写法（见 `Repository.expandTagAliases`）。

/// 标签 → 中文规范名；未归组返回 null。
String? tagZh(String raw) => tagGroupNameOf(raw);

/// 显示用：中文与原标签相同（或标签本身已是中文）时不重复显示。
String? tagZhForDisplay(String raw) {
  final zh = tagZh(raw);
  if (zh == null) return null;
  if (zh == raw.trim()) return null;
  return zh;
}

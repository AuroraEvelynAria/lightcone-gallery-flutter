import 'package:flutter/material.dart';

import '../data/tag_zh.dart';

/// 标签 chip：上面原标签，下面一行中文小字（查不到中文就只显示原标签）。
///
/// 中文只是**显示辅助**：点击仍按原标签筛选，不改变数据语义。
class TagChip extends StatelessWidget {
  const TagChip({super.key, required this.tag, this.onPressed});

  final String tag;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final zh = tagZhForDisplay(tag);
    return ActionChip(
      label: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tag),
          if (zh != null)
            Text(
              zh,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                height: 1.2,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      onPressed: onPressed,
    );
  }
}

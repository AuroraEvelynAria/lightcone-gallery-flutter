import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../data/color_bucket.dart';
import '../data/models.dart';
import '../media/thumbnail_provider.dart';
import '../state/app_settings.dart';
import '../state/app_state.dart';
import 'artwork_card.dart';
import 'artwork_detail_screen.dart';
import 'desktop/artwork_menu.dart';
import 'viewer_screen.dart';

/// 通用图库：pixez 式作品卡瀑布流 + 分页（预览 / 标题 / 画师 / 收藏心）。
/// 网格里只显示**系统缩略图**（见 MediaThumbnail），原图只在检视器里解一次。
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, required this.state});

  final AppState state;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  static const _pageSize = 120;

  final _rows = <ImageRow>[];
  final _controller = ScrollController();
  bool _loading = false;
  bool _hasMore = true;
  bool _favoriteOnly = false;
  bool _descending = true;

  /// AI 三态：null 不限 / true 仅 AI / false 仅非 AI。
  bool? _aiOnly;
  bool _hideR18 = false;
  String? _artistUid;
  String? _artistName;
  int _lastVersion = 0;

  /// Bing 式筛选：方向（0 任意 / 1 竖 / 2 横 / 3 方）、分辨率档（0 任意 /
  /// 1 小 / 2 中 / 3 大）、主色调桶（-1 任意，其余见 ColorBucket）。
  int _orientation = 0;
  int _sizeBucket = 0;
  int _colorBucket = -1;

  _GalleryFilter get _filter => _GalleryFilter(
    orientation: _orientation,
    sizeBucket: _sizeBucket,
    colorBucket: _colorBucket,
  );

  @override
  void initState() {
    super.initState();
    _lastVersion = widget.state.dataVersion;
    widget.state.addListener(_onStateChanged);
    _controller.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted) return;
    if (_lastVersion != widget.state.dataVersion) {
      _lastVersion = widget.state.dataVersion;
      _reload();
    } else {
      setState(() {}); // 扫描进行中等 UI 状态
    }
  }

  void _onScroll() {
    if (_controller.position.extentAfter < 800) _loadMore();
  }

  /// 选画师：按作品数降序列出，量大的人排前面。
  Future<void> _pickArtist() async {
    final artists = await widget.state.repo.artistCounts(limit: 300);
    if (!mounted) return;
    if (artists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('还没有识别到画师，先扫描或补全元数据')),
      );
      return;
    }
    final picked = await showModalBottomSheet<ArtistCount>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          itemCount: artists.length,
          itemBuilder: (context, i) {
            final a = artists[i];
            return ListTile(
              dense: true,
              title: Text(
                a.name.isEmpty ? a.uid : a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(a.uid),
              trailing: Text(a.count.toString()),
              onTap: () => Navigator.of(context).pop(a),
            );
          },
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _artistUid = picked.uid;
      _artistName = picked.name.isEmpty ? picked.uid : picked.name;
    });
    _reload();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() {
      _rows.clear();
      _hasMore = true;
      _loading = false;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    _loading = true;
    final page = await widget.state.repo.imagesPage(
      favoriteOnly: _favoriteOnly,
      aiOnly: _aiOnly,
      xRestrict: _hideR18 ? 0 : -1,
      artistUid: _artistUid,
      orientation: _orientation,
      sizeBucket: _sizeBucket,
      colorBucket: _colorBucket,
      descending: _descending,
      offset: _rows.length,
      limit: _pageSize,
    );
    if (!mounted) return;
    setState(() {
      _rows.addAll(page);
      _loading = false;
      _hasMore = page.length >= _pageSize;
    });
  }

  void _openItem(int index) {
    final row = _rows[index];
    // pixez 命名的图有作品可查：进详情页（标题 / 画师 / 标签 / 收藏）；
    // 其余图片退回纯检视器。
    final parsed = row.pid == null ? null : parsePid(row.filename);
    if (parsed != null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ArtworkDetailScreen(
            state: widget.state,
            pid: parsed.$1,
            initialPage: parsed.$2,
            heroTag: 'img-${row.id}',
            onFavoriteChanged: (favorite) {
              if (!mounted) return;
              final at = _rows.indexWhere((r) => r.id == row.id);
              if (at < 0) return;
              setState(() => _rows[at] = _rows[at].copyWith(isFavorite: favorite));
            },
          ),
        ),
      );
      return;
    }
    final items = _rows
        .map((row) => ViewerItem(
              path: row.path,
              title: row.filename,
              aspectRatio: (row.width != null &&
                      row.height != null &&
                      row.height! > 0)
                  ? row.width! / row.height!
                  : 0,
            ))
        .toList(growable: false);
    Navigator.of(context).push(viewerRoute(items: items, initialIndex: index));
  }

  String _titleOf(ImageRow row) {
    final title = row.title?.trim() ?? '';
    return title.isEmpty ? row.filename : title;
  }

  String _artistOf(ImageRow row) {
    final name = (row.artistName ?? row.artistAccount ?? '').trim();
    if (name.isNotEmpty) return name;
    return parseArtist(row.path)?.$2 ?? '未分类';
  }

  /// 打开 Bing 式筛选面板。桌面用居中对话框（宽窗口里从底部弹 sheet
  /// 是手机控件），移动端保持拖柄 bottom sheet；两种呈现共用同一份内容件。
  Future<void> _openFilterPanel() async {
    final result = Platform.isWindows
        ? await showDialog<_GalleryFilter>(
            context: context,
            builder: (context) => Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: _GalleryFilterPanel(initial: _filter),
                ),
              ),
            ),
          )
        : await showModalBottomSheet<_GalleryFilter>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (context) => Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: _GalleryFilterPanel(initial: _filter),
            ),
          );
    if (result == null || !mounted) return;
    if (result == _filter) return;
    setState(() {
      _orientation = result.orientation;
      _sizeBucket = result.sizeBucket;
      _colorBucket = result.colorBucket;
    });
    _reload();
  }

  Future<void> _toggleFavorite(int index) async {
    final row = _rows[index];
    final next = !row.isFavorite;
    setState(() => _rows[index] = row.copyWith(isFavorite: next));
    final pid = row.pid;
    if (pid == null) {
      await widget.state.repo.setFavorite(row.id, next);
      return;
    }
    final updated = await widget.state.repo.setPidFavorite(pid, next);
    if (!mounted) return;
    if (updated == 0) {
      final at = _rows.indexWhere((r) => r.id == row.id);
      if (at >= 0) {
        setState(() => _rows[at] = _rows[at].copyWith(isFavorite: !next));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('收藏失败：这张不在图库里')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final columns = AppSettingsScope.of(context).gridColumns;
    final media = MediaQuery.of(context);
    final effective = columns > 0 ? columns : (media.size.width / 120).round().clamp(2, 6);
    // 方形缩略图会被竖卡裁成 3:4：按长边要，别只按格宽
    final cellPx = media.size.width * media.devicePixelRatio / effective;
    final thumbSize = (cellPx * 1.6).round().clamp(320, 1024);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      // Bing 式筛选的入口：方向 / 分辨率 / 主色调都在面板里。
                      // 有激活条件时 chip 直接显示摘要，一眼知道现在筛着什么。
                      FilterChip(
                        avatar: Icon(
                          Icons.tune,
                          size: 18,
                          color: _filter.isActive
                              ? Theme.of(context).colorScheme.primary
                              : null,
                        ),
                        label: Text(_filter.summary.isEmpty ? '筛选' : _filter.summary),
                        selected: _filter.isActive,
                        onSelected: (_) => _openFilterPanel(),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('收藏'),
                        selected: _favoriteOnly,
                        onSelected: (value) {
                          setState(() => _favoriteOnly = value);
                          _reload();
                        },
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(_descending ? '最新' : '最早'),
                        selected: _descending,
                        onSelected: (value) {
                          setState(() => _descending = value);
                          _reload();
                        },
                      ),
                      const SizedBox(width: 8),
                      // 三个筛选维度按「能砍掉多少」排序排的：
                      // 画师（本地库 99.5% 有画师）、AI（约六成）、R-18。
                      FilterChip(
                        label: Text(
                          _aiOnly == null
                              ? 'AI'
                              : (_aiOnly! ? '仅 AI' : '非 AI'),
                        ),
                        selected: _aiOnly != null,
                        onSelected: (_) {
                          setState(() {
                            _aiOnly = _aiOnly == null
                                ? true
                                : (_aiOnly! ? false : null);
                          });
                          _reload();
                        },
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('隐藏 R-18'),
                        selected: _hideR18,
                        onSelected: (value) {
                          setState(() => _hideR18 = value);
                          _reload();
                        },
                      ),
                      const SizedBox(width: 8),
                      if (_artistUid == null)
                        ActionChip(
                          avatar: const Icon(Icons.person_outline, size: 18),
                          label: const Text('画师'),
                          onPressed: _pickArtist,
                        )
                      else
                        InputChip(
                          avatar: const Icon(Icons.person, size: 18),
                          label: Text(
                            _artistName ?? '画师',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: () {
                            setState(() {
                              _artistUid = null;
                              _artistName = null;
                            });
                            _reload();
                          },
                        ),
                    ],
                  ),
                ),
              ),
              // 这里原来有个「已加载 N 张」的计数，把「画师」chip 挤出了屏幕。
              // 计数信息量低（滚动时自己就能感知位置），让位给筛选项。
            ],
          ),
        ),
        Expanded(
          child: _rows.isEmpty
              ? _empty()
              : MasonryGridView.count(
                  controller: _controller,
                  padding: const EdgeInsets.all(12),
                  crossAxisCount: effective,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  itemCount: _rows.length,
                  itemBuilder: (context, index) {
                    final row = _rows[index];
                    return ArtworkCard(
                      image: cardImageProvider(
                        mediaId: row.mediaId,
                        path: row.path,
                        columns: effective,
                        cellPx: cellPx,
                        thumbSize: thumbSize,
                      ),
                      aspectRatio: row.aspectRatio,
                      title: _titleOf(row),
                      artist: _artistOf(row),
                      favorite: row.isFavorite,
                      pageCount: row.pageTotal,
                      xRestrict: row.xRestrict,
                      heroTag: 'img-${row.id}',
                      onTap: () => _openItem(index),
                      onLongPress: () => _toggleFavorite(index),
                      onFavorite: () => _toggleFavorite(index),
                      onContextMenu: (position) => showArtworkContextMenu(
                        context: context,
                        globalPosition: position,
                        pid: row.pid,
                        favorite: row.isFavorite,
                        primaryPath: row.path,
                        onOpen: () => _openItem(index),
                        onToggleFavorite: () => _toggleFavorite(index),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _empty() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('图库还是空的'),
          const SizedBox(height: 4),
          Text(
            '右上角 ↻ 扫描图库，或进设置导入桌面备份',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// 一次筛选面板的取值集合。全默认值 = 无筛选。
class _GalleryFilter {
  const _GalleryFilter({
    this.orientation = 0,
    this.sizeBucket = 0,
    this.colorBucket = -1,
  });

  final int orientation;
  final int sizeBucket;
  final int colorBucket;

  bool get isActive =>
      orientation != 0 || sizeBucket != 0 || colorBucket >= 0;

  /// chip 上的摘要（「横图 · 蓝」）；无激活条件时为空串。
  String get summary {
    final parts = <String>[];
    switch (orientation) {
      case 1:
        parts.add('竖图');
      case 2:
        parts.add('横图');
      case 3:
        parts.add('方图');
    }
    switch (sizeBucket) {
      case 1:
        parts.add('小图');
      case 2:
        parts.add('中图');
      case 3:
        parts.add('大图');
    }
    for (final bucket in kColorBuckets) {
      if (bucket.id == colorBucket) parts.add(bucket.label);
    }
    return parts.join(' · ');
  }

  @override
  bool operator ==(Object other) =>
      other is _GalleryFilter &&
      other.orientation == orientation &&
      other.sizeBucket == sizeBucket &&
      other.colorBucket == colorBucket;

  @override
  int get hashCode => Object.hash(orientation, sizeBucket, colorBucket);
}

/// 筛选面板的**内容件**（呈现形式由调用方决定：桌面 Dialog / 移动 sheet）。
///
/// 面板内部持一份草稿，点「完成」才回传 —— 弹层后面看不见实时变化，
/// 逐项立即生效反而让人困惑。
class _GalleryFilterPanel extends StatefulWidget {
  const _GalleryFilterPanel({required this.initial});

  final _GalleryFilter initial;

  @override
  State<_GalleryFilterPanel> createState() => _GalleryFilterPanelState();
}

class _GalleryFilterPanelState extends State<_GalleryFilterPanel> {
  late _GalleryFilter _draft = widget.initial;

  void _done() => Navigator.of(context).pop(_draft);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('筛选', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Text('方向', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('全部')),
            ButtonSegment(value: 2, label: Text('横')),
            ButtonSegment(value: 1, label: Text('竖')),
            ButtonSegment(value: 3, label: Text('方')),
          ],
          selected: {_draft.orientation},
          onSelectionChanged: (selection) => setState(
            () => _draft = _GalleryFilter(
              orientation: selection.first,
              sizeBucket: _draft.sizeBucket,
              colorBucket: _draft.colorBucket,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text('大小', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('全部')),
            ButtonSegment(value: 1, label: Text('小')),
            ButtonSegment(value: 2, label: Text('中')),
            ButtonSegment(value: 3, label: Text('大')),
          ],
          selected: {_draft.sizeBucket},
          onSelectionChanged: (selection) => setState(
            () => _draft = _GalleryFilter(
              orientation: _draft.orientation,
              sizeBucket: selection.first,
              colorBucket: _draft.colorBucket,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text('颜色', style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final bucket in kColorBuckets)
              _SwatchDot(
                bucket: bucket,
                selected: _draft.colorBucket == bucket.id,
                onTap: () => setState(
                  () => _draft = _GalleryFilter(
                    orientation: _draft.orientation,
                    sizeBucket: _draft.sizeBucket,
                    colorBucket: _draft.colorBucket == bucket.id
                        ? -1
                        : bucket.id,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '颜色按封面计算；后台还在补算的图暂不进入颜色筛选结果。',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() => _draft = const _GalleryFilter()),
              child: const Text('清除筛选'),
            ),
            const Spacer(),
            FilledButton(onPressed: _done, child: const Text('完成')),
          ],
        ),
      ],
    );
  }
}

/// 颜色 swatch：32px 圆点，选中加主色描边。名字放 tooltip（桌面悬停可见）。
class _SwatchDot extends StatelessWidget {
  const _SwatchDot({
    required this.bucket,
    required this.selected,
    required this.onTap,
  });

  final ColorBucketInfo bucket;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: bucket.label,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: Color(bucket.swatch),
            shape: BoxShape.circle,
            border: Border.all(
              width: selected ? 3 : 1,
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: selected
              ? Icon(Icons.check, size: 18, color: scheme.onPrimary)
              : null,
        ),
      ),
    );
  }
}


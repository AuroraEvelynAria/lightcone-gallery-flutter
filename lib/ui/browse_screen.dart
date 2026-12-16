import 'dart:io';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/tag_groups.dart';
import '../data/tag_zh.dart';
import '../state/app_state.dart';
import 'artist_avatar_view.dart';
import 'artist_screen.dart';
import 'filtered_artworks_screen.dart';

/// 分类：画师 / 标签两个维度，按作品数排序。点进去是筛选后的作品瀑布流。
class BrowseScreen extends StatefulWidget {
  const BrowseScreen({super.key, required this.state});

  final AppState state;

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  List<ArtistCount> _artists = const [];
  List<TagSummary> _tags = const [];
  List<TagGalleryRow> _galleries = const [];
  int _aiCount = 0;
  bool _loading = true;
  int _tab = 0;
  int _lastVersion = 0;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _lastVersion = widget.state.dataVersion;
    widget.state.addListener(_onStateChanged);
    _load();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (!mounted) return;
    if (_lastVersion != widget.state.dataVersion) {
      _lastVersion = widget.state.dataVersion;
      _load();
    }
  }

  Future<void> _load() async {
    final repo = widget.state.repo;
    final artists = await repo.artistCounts();
    final tags = await repo.tagSummaries();
    final galleries = await repo.tagGalleries();
    final aiCount = await repo.aiArtworkCount();
    if (!mounted) return;
    setState(() {
      _artists = artists;
      _tags = tags;
      _galleries = galleries;
      _aiCount = aiCount;
      _loading = false;
    });
  }

  /// 内存内过滤：标签几千个时，靠搜索而不是靠翻。
  List<ArtistCount> get _visibleArtists {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _artists;
    return _artists
        .where((a) => a.name.toLowerCase().contains(q) || a.uid.contains(q))
        .toList();
  }

  List<TagSummary> get _visibleTags {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _tags;
    // 组名和组内写法都能搜：输「流萤」「firefly」「ホタル」都出同一行。
    return _tags
        .where(
          (t) =>
              t.name.toLowerCase().contains(q) ||
              t.aliases.any((alias) => alias.toLowerCase().contains(q)),
        )
        .toList();
  }

  /// 合成的「AI生成」标签：空搜索或搜 AI 时置顶，别的时候不占位置。
  bool get _showAi {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || 'ai生成'.contains(q) || 'ai'.contains(q);
  }

  /// 画廊按名字过滤（桌面存的组合，数量一般不多）。
  List<TagGalleryRow> get _visibleGalleries {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _galleries;
    return _galleries
        .where(
          (g) =>
              g.name.toLowerCase().contains(q) ||
              g.tags.any((t) => t.toLowerCase().contains(q)),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final artists = _visibleArtists;
    final tags = _visibleTags;
    final galleries = _visibleGalleries;
    final matching = _query.trim().isNotEmpty;
    return Column(
      children: [
        // 标签几千个，翻是翻不过来的：搜索框直接过滤当前维度
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: switch (_tab) {
                0 => '搜索画师（名字或 UID）',
                1 => '搜索标签',
                _ => '搜索画廊',
              },
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              FilterChip(
                label: Text('画师 ${_artists.length}'),
                selected: _tab == 0,
                onSelected: (_) => setState(() => _tab = 0),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text('标签 ${_tags.length}'),
                selected: _tab == 1,
                onSelected: (_) => setState(() => _tab = 1),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text('画廊 ${_galleries.length}'),
                selected: _tab == 2,
                onSelected: (_) => setState(() => _tab = 2),
              ),
              if (matching) ...[
                const Spacer(),
                Text(
                  '匹配 ${switch (_tab) {
                    0 => artists.length,
                    1 => tags.length,
                    _ => galleries.length,
                  }}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ],
          ),
        ),
        Expanded(child: _buildBody(artists, tags, galleries)),
      ],
    );
  }

  Widget _buildBody(
    List<ArtistCount> artists,
    List<TagSummary> tags,
    List<TagGalleryRow> galleries,
  ) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    switch (_tab) {
      case 0:
        if (artists.isEmpty) return const Center(child: Text('没有匹配的画师'));
        return ListView.builder(
          itemCount: artists.length,
          itemBuilder: (context, index) {
            final artist = artists[index];
            return ListTile(
              // 只显示批量补好的头像（fetch=false）：一屏几十行不能逐行联网
              leading: ArtistAvatarView(
                // dataVersion 变了就换 key：补完头像后不用重启/切 tab
                key: ValueKey(
                  'avatar-${artist.uid}-${widget.state.dataVersion}',
                ),
                state: widget.state,
                uid: artist.uid,
                name: artist.name,
                radius: 18,
                fetch: false,
              ),
              title: Text(artist.name),
              subtitle: Text(artist.uid),
              trailing: Text('${artist.count} 张'),
              onTap: () => _openArtist(context, artist),
            );
          },
        );
      case 1:
        // 原始 AI 标签（AI生成 / AIイラスト / ai…）都被合成标签收编，
        // 避免同一个意思在列表里出现七八次。组内全是 AI 写法的组也一起收编。
        final visible = tags
            .where(
              (t) => !(t.isGroup
                  ? t.aliases.isNotEmpty &&
                        t.aliases.every((alias) => looksLikeAiTag(alias))
                  : looksLikeAiTag(t.name)),
            )
            .toList(growable: false);
        final showAi = _showAi;
        if (visible.isEmpty && !showAi) {
          return const Center(child: Text('没有匹配的标签'));
        }
        return ListView.builder(
          itemCount: visible.length + (showAi ? 1 : 0),
          itemBuilder: (context, index) {
            if (showAi && index == 0) {
              return ListTile(
                leading: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'AI生成',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                title: const Text('只看 AI 生成的作品'),
                subtitle: const Text('Pixiv AI 标记 / AI 标签汇总'),
                trailing: Text('$_aiCount 张'),
                onTap: () =>
                    _openFiltered(context, title: 'AI生成', aiOnly: true),
              );
            }
            final tag = visible[showAi ? index - 1 : index];
            if (tag.isGroup) {
              // 组行：中文规范名 + 库内实际存在的其他写法。
              final others = displayTagAliases(tag.aliases, tag.name);
              final preview = others.isEmpty
                  ? ''
                  : others.length <= 3
                  ? others.join(' · ')
                  : '${others.take(3).join(' · ')} …';
              return ListTile(
                title: Text(tag.name),
                subtitle: preview.isEmpty
                    ? null
                    : Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                trailing: Text('${tag.count} 张'),
                onTap: () => _openFiltered(
                  context,
                  title: '#${tag.name}',
                  tags: tag.aliases,
                  matchAny: true,
                ),
              );
            }
            final zh = tagZhForDisplay(tag.name);
            return ListTile(
              title: Text(tag.name),
              subtitle: zh == null
                  ? null
                  : Text(
                      zh,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
              trailing: Text('${tag.count} 张'),
              onTap: () => _openFiltered(
                context,
                title: '#${tag.name}',
                tags: tag.aliases,
                matchAny: true,
              ),
            );
          },
        );
      default:
        final body = galleries.isEmpty
            ? Center(
                child: Text(
                  Platform.isWindows
                      ? '还没有标签画廊\n点上方「新建画廊」创建第一个'
                      : '还没有标签画廊\n在桌面端建好画廊后，这里会同步显示',
                  textAlign: TextAlign.center,
                ),
              )
            : ListView.builder(
                itemCount: galleries.length,
                itemBuilder: (context, index) {
                  final gallery = galleries[index];
                  return ListTile(
                    leading: const Icon(Icons.collections_bookmark_outlined),
                    title: Text(gallery.name),
                    subtitle: Text(
                      gallery.tags.isEmpty ? '空画廊' : gallery.tags.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (gallery.rating >= 0) Text('≥${gallery.rating}★'),
                        if (Platform.isWindows)
                          PopupMenuButton<String>(
                            tooltip: '画廊操作',
                            onSelected: (value) {
                              if (value == 'edit') {
                                _editGallery(gallery);
                              } else if (value == 'delete') {
                                _deleteGallery(gallery);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('编辑画廊')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('删除画廊'),
                              ),
                            ],
                          ),
                      ],
                    ),
                    onTap: () => _openFiltered(
                      context,
                      title: gallery.name,
                      tags: gallery.tags,
                      matchAny: gallery.matchMode == 'any',
                    ),
                  );
                },
              );
        if (!Platform.isWindows) return body;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Text('标签画廊', style: Theme.of(context).textTheme.titleSmall),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _createGallery,
                    icon: const Icon(Icons.add),
                    label: const Text('新建画廊'),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        );
    }
  }

  Future<void> _createGallery() async {
    final draft = await showDialog<_GalleryDraft>(
      context: context,
      builder: (_) => const _GalleryEditorDialog(),
    );
    if (draft == null || !mounted) return;
    await widget.state.repo.createTagGallery(
      name: draft.name,
      tags: draft.tags,
      matchMode: draft.matchMode,
    );
    widget.state.bumpData();
  }

  Future<void> _editGallery(TagGalleryRow gallery) async {
    final draft = await showDialog<_GalleryDraft>(
      context: context,
      builder: (_) => _GalleryEditorDialog(initial: gallery),
    );
    if (draft == null || !mounted) return;
    await widget.state.repo.updateTagGallery(
      gallery.id,
      name: draft.name,
      tags: draft.tags,
      matchMode: draft.matchMode,
      rating: gallery.rating,
    );
    widget.state.bumpData();
  }

  Future<void> _deleteGallery(TagGalleryRow gallery) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('删除「${gallery.name}」？'),
        content: const Text('只删画廊本身，不会删作品。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await widget.state.repo.deleteTagGallery(gallery.id);
    widget.state.bumpData();
  }

  void _openFiltered(
    BuildContext context, {
    required String title,
    String? artistUid,
    List<String> tags = const [],
    bool matchAny = false,
    bool aiOnly = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FilteredArtworksScreen(
          state: widget.state,
          title: title,
          artistUid: artistUid,
          tags: tags,
          tagsMatchAny: matchAny,
          aiOnly: aiOnly,
        ),
      ),
    );
  }

  /// 画师走画师页（有汇总头部），不再进裸筛选页。
  void _openArtist(BuildContext context, ArtistCount artist) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtistScreen(
          state: widget.state,
          uid: artist.uid,
          initialName: artist.name,
        ),
      ),
    );
  }
}

class _GalleryDraft {
  const _GalleryDraft(this.name, this.tags, this.matchMode);

  final String name;
  final List<String> tags;
  final String matchMode;
}

/// 桌面端标签画廊编辑：名称 + 标签 + any/all。Android 依旧是只读。
class _GalleryEditorDialog extends StatefulWidget {
  const _GalleryEditorDialog({this.initial});

  final TagGalleryRow? initial;

  @override
  State<_GalleryEditorDialog> createState() => _GalleryEditorDialogState();
}

class _GalleryEditorDialogState extends State<_GalleryEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _tagsController;
  late String _matchMode;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _tagsController = TextEditingController(
      text: initial?.tags.join(', ') ?? '',
    );
    _matchMode = initial?.matchMode == 'any' ? 'any' : 'all';
    _nameController.addListener(_onChanged);
    _tagsController.addListener(_onChanged);
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    _nameController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  List<String> get _tags => _tagsController.text
      .split(RegExp(r'[,，、\s]+'))
      .map((tag) => tag.trim())
      .where((tag) => tag.isNotEmpty)
      .toSet()
      .toList(growable: false);

  bool get _canSave =>
      _nameController.text.trim().isNotEmpty && _tags.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? '新建标签画廊' : '编辑标签画廊'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '名称',
                hintText: '例如：全年龄 / 蓝色系',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tagsController,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: '标签',
                hintText: '用逗号或空格分隔',
                helperText: '点进画廊时按这些标签筛作品',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'all',
                  label: Text('同时满足'),
                  icon: Icon(Icons.join_inner),
                ),
                ButtonSegment(
                  value: 'any',
                  label: Text('任一满足'),
                  icon: Icon(Icons.join_full),
                ),
              ],
              selected: {_matchMode},
              onSelectionChanged: (values) =>
                  setState(() => _matchMode = values.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _canSave
              ? () => Navigator.pop(
                  context,
                  _GalleryDraft(_nameController.text.trim(), _tags, _matchMode),
                )
              : null,
          child: const Text('保存'),
        ),
      ],
    );
  }
}

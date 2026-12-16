import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../data/models.dart';
import '../data/tag_groups.dart';
import '../media/media_channel.dart';
import '../media/thumbnail_provider.dart';
import '../state/app_settings.dart';
import '../state/app_state.dart';
import 'artwork_card.dart';
import 'artwork_detail_screen.dart';
import 'blur_thumb.dart';
import 'desktop/artwork_menu.dart';
import 'filtered_artworks_screen.dart';
import 'glass_surface.dart';
import 'page_badge.dart';
import 'viewer_screen.dart';

/// 外部「以图搜图」工具站（Pixez 搜索框旁边同款入口思路）。
///
/// 站点是 JS 动态渲染的反向搜图页，不接受 `?url=` / `?q=` 参数 ——
/// 只做浏览器入口，上传或粘贴图片由站点自己处理。换地址只改这一处。
const String kReverseImageSearchUrl =
    'https://fourevergreight.blogspot.com/p/image.html';

/// 全局检索：作品按 PID / 标题 / 画师 / 标签，图片按文件名。
/// 输入防抖 300ms —— 跟手又不打爆 SQL。
///
/// 控制器可以外部注入（[controller]）：桌面壳把搜索框收进顶部工具栏后，
/// 工具栏与这里共用同一个 [TextEditingController]，两处输入永远同步。
/// 不传就自己建一个（手机端的用法，行为不变）。[showInlineSearch] 为 false
/// 时不再渲染页内那条搜索框（桌面已经有工具栏的了）。
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.state,
    this.controller,
    this.focusNode,
    this.showInlineSearch = true,
  });

  final AppState state;

  /// 外部共享的搜索控制器；null = 本页自建。
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// 是否渲染页内的搜索输入框。
  final bool showInlineSearch;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<ArtworkRow> _artworks = const [];
  List<ImageRow> _images = const [];
  List<TagGroupHit> _tagGroups = const [];
  bool _searching = false;
  int _tab = 0;

  /// 悬浮玻璃顶栏的高度：结果列表的 padding 要垫这么多，内容才会
  /// 从玻璃后面滚过去（首帧用估值，第一帧后实测校准）。
  final GlobalKey _headerKey = GlobalKey();
  double _headerHeight = 116;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    // 外部控制器可能带进已有的文字（切到搜索 tab 前先在工具栏打过字）
    if (_controller.text.trim().isNotEmpty) {
      _search(_controller.text.trim());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onChanged);
    // 只清自己建的；外部注入的由外部负责释放。
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    final value = _controller.text;
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _query = '';
        _artworks = const [];
        _images = const [];
        _tagGroups = const [];
      });
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _search(value.trim()),
    );
  }

  /// 打开外部搜图站（系统浏览器）。失败时给个明确提示，别静默。
  Future<void> _openReverseImageSearch() async {
    final ok = await MediaChannel.openUrl(kReverseImageSearchUrl);
    if (!mounted || ok) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('没有可以打开浏览器的应用')));
  }

  Future<void> _search(String query) async {
    setState(() {
      _query = query;
      _searching = true;
    });
    final repo = widget.state.repo;
    final results = await Future.wait([
      repo.searchArtworks(query),
      repo.searchImages(query),
      // 标签组：输入中文/日文/英文任一写法都能命中，解决「标签字面搜不到」。
      repo.searchTagGroups(query),
    ]);
    if (!mounted || _query != query) return; // 输入已变：丢弃过期响应
    setState(() {
      _artworks = results[0] as List<ArtworkRow>;
      _images = results[1] as List<ImageRow>;
      _tagGroups = results[2] as List<TagGroupHit>;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showInlineSearch) {
      // 桌面：搜索框在工具栏，页内只有组卡片 + chips + 结果（不玻璃）。
      return Column(
        children: [
          if (_tagGroups.isNotEmpty) _tagGroupResults(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _chipsRow(),
          ),
          Expanded(child: _resultsBody(topInset: 0)),
        ],
      );
    }
    // 手机：结果列表在底层滚动，搜索框 / 组卡片 / chips 悬浮在玻璃顶栏里
    // —— 内容从玻璃后面穿过去，毛玻璃才有东西可透（背景是纯色时看不出来）。
    if (widget.showInlineSearch) _scheduleHeaderMeasure();
    return Stack(
      children: [
        Positioned.fill(child: _resultsBody(topInset: _headerHeight)),
        Align(
          alignment: Alignment.topCenter,
          child: GlassSurface(
            enabled: AppSettingsScope.of(context).glassEffect,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                key: _headerKey,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            focusNode: widget.focusNode,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'PID / 标题 / 画师 / 标签 / 文件名',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _controller.text.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.clear),
                                      onPressed: _controller.clear,
                                    ),
                              isDense: true,
                              // 玻璃顶栏上的内衬胶囊：轻 tint + 圆角，聚焦描边用 accent。
                              filled: true,
                              fillColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.45),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: Theme.of(context).colorScheme.primary
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 搜图站在另一个标签页/浏览器里用，不抢当前搜索的焦点。
                        IconButton(
                          icon: const Icon(Icons.image_search),
                          tooltip: '以图搜图（外部网站）',
                          onPressed: _openReverseImageSearch,
                        ),
                      ],
                    ),
                  ),
                  if (_tagGroups.isNotEmpty) _tagGroupResults(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: _chipsRow(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 结果区统一垫上玻璃顶栏的高度（桌面为 0）。
  Widget _resultsBody({required double topInset}) {
    final Widget body;
    if (_searching) {
      body = const Center(child: Text('搜索中…'));
    } else if (_query.isEmpty) {
      body = const Center(
        child: Text(
          '输入关键词\n作品按 PID / 标题 / 画师 / 标签匹配，图片按文件名匹配',
          textAlign: TextAlign.center,
        ),
      );
    } else if (_tab == 0) {
      body = _artworkResults();
    } else {
      body = _imageResults();
    }
    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: body,
    );
  }

  /// 每帧后实测玻璃顶栏高度，稳定后不再 setState。
  void _scheduleHeaderMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _headerKey.currentContext;
      final height = context?.size?.height ?? 0;
      if (height > 0 && (height - _headerHeight).abs() > 1) {
        setState(() => _headerHeight = height);
      }
    });
  }

  Widget _chipsRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        FilterChip(
          label: Text('作品${_artworks.isEmpty ? '' : ' ${_artworks.length}'}'),
          selected: _tab == 0,
          onSelected: (_) => setState(() => _tab = 0),
        ),
        const SizedBox(width: 8),
        FilterChip(
          label: Text('图片${_images.isEmpty ? '' : ' ${_images.length}'}'),
          selected: _tab == 1,
          onSelected: (_) => setState(() => _tab = 1),
        ),
      ],
    );
  }

  /// 搜索命中的标签组：中文/日文/英文任一写法都能到这里。
  Widget _tagGroupResults() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Column(
        children: [
          for (final hit in _tagGroups)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.tag, size: 18),
                title: Text('标签组 · ${hit.name}'),
                subtitle: () {
                  final others = displayTagAliases(
                    hit.aliases,
                    hit.name,
                  ).take(3).join(' · ');
                  return others.isEmpty
                      ? null
                      : Text(
                          others,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        );
                }(),
                trailing: Text('${hit.count} 张'),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FilteredArtworksScreen(
                        state: widget.state,
                        title: hit.name,
                        tags: hit.aliases,
                        tagsMatchAny: true,
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  String _titleOf(ArtworkRow row) {
    final title = row.title?.trim() ?? '';
    return title.isEmpty ? 'PID ${row.pid}' : title;
  }

  String _artistOf(ArtworkRow row) {
    final name = (row.artistName ?? row.artistAccount ?? '').trim();
    if (name.isNotEmpty) return name;
    return parseArtist(row.originalPath)?.$2 ?? '未知画师';
  }

  void _openArtwork(ArtworkRow row) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtworkDetailScreen(
          state: widget.state,
          pid: row.pid,
          initialPage: row.page,
          heroTag: 'search-${row.id}',
          onFavoriteChanged: (favorite) {
            if (!mounted) return;
            final at = _artworks.indexWhere((r) => r.id == row.id);
            if (at >= 0) {
              setState(
                () =>
                    _artworks[at] = _artworks[at].copyWith(favorite: favorite),
              );
            }
          },
        ),
      ),
    );
  }

  Future<void> _toggleArtworkFavorite(ArtworkRow row) async {
    final at = _artworks.indexWhere((r) => r.id == row.id);
    if (at < 0) return;
    final next = !row.favorite;
    setState(() => _artworks[at] = row.copyWith(favorite: next));
    final updated = await widget.state.repo.setPidFavorite(row.pid, next);
    if (!mounted || updated > 0) return;
    final back = _artworks.indexWhere((r) => r.id == row.id);
    if (back >= 0) {
      setState(
        () => _artworks[back] = _artworks[back].copyWith(favorite: !next),
      );
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('这张不在图库里，收藏只对图库图片生效')));
  }

  Widget _artworkResults() {
    if (_artworks.isEmpty) return const Center(child: Text('作品没有匹配结果'));
    return LayoutBuilder(
      builder: (context, constraints) {
        final preferred = AppSettingsScope.of(context).gridColumns;
        final columns = preferred > 0
            ? preferred
            : (constraints.maxWidth / 120).round().clamp(2, 6);
        final media = MediaQuery.of(context);
        final cellPx = media.size.width * media.devicePixelRatio / columns;
        final thumbSize = (cellPx * 1.6).round().clamp(320, 1024);
        return MasonryGridView.count(
          padding: const EdgeInsets.all(8),
          crossAxisCount: columns,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          itemCount: _artworks.length,
          itemBuilder: (context, index) {
            final row = _artworks[index];
            return ArtworkCard(
              image: cardImageProvider(
                mediaId: row.mediaId,
                path: row.originalPath,
                columns: columns,
                cellPx: cellPx,
                thumbSize: thumbSize,
              ),
              aspectRatio: row.aspectRatio,
              title: _titleOf(row),
              artist: _artistOf(row),
              favorite: row.favorite,
              pageCount: row.pageTotal,
              xRestrict: row.xRestrict ?? 0,
              heroTag: 'search-${row.id}',
              onTap: () => _openArtwork(row),
              onFavorite: () => _toggleArtworkFavorite(row),
              onContextMenu: (position) => showArtworkContextMenu(
                context: context,
                globalPosition: position,
                pid: row.pid,
                favorite: row.favorite,
                primaryPath: row.originalPath,
                onOpen: () => _openArtwork(row),
                onToggleFavorite: () => _toggleArtworkFavorite(row),
              ),
            );
          },
        );
      },
    );
  }

  Widget _imageResults() {
    if (_images.isEmpty) return const Center(child: Text('图片没有匹配结果'));
    final media = MediaQuery.of(context);
    final thumbSize = (media.size.width * media.devicePixelRatio / 3)
        .round()
        .clamp(200, 640);
    return GridView.builder(
      padding: const EdgeInsets.all(6),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 120,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemCount: _images.length,
      itemBuilder: (context, index) {
        final row = _images[index];
        return GestureDetector(
          onTap: () {
            // 图库按作品归组后，图片结果也进作品详情（长图 + 单张）
            final parsed = row.pid == null ? null : parsePid(row.filename);
            if (parsed != null) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ArtworkDetailScreen(
                    state: widget.state,
                    pid: parsed.$1,
                    initialPage: parsed.$2,
                  ),
                ),
              );
              return;
            }
            final items = [
              ViewerItem(
                path: row.path,
                title: row.filename,
                aspectRatio:
                    (row.width != null && row.height != null && row.height! > 0)
                    ? row.width! / row.height!
                    : 0,
              ),
            ];
            Navigator.of(context)
                .push(viewerRoute(items: items, initialIndex: 0));
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                blurR18IfNeeded(
                  context,
                  row.xRestrict,
                  Image(
                    image: imageProviderFor(
                      row.mediaId,
                      row.path,
                      size: thumbSize,
                    ),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
                if (row.pageTotal > 1)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: PageBadge(count: row.pageTotal),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../data/organize.dart';
import '../state/app_settings.dart';
import '../state/app_state.dart';
import 'brand.dart';
import 'directory_picker.dart';
import 'meta_sheet.dart';
import 'palettes.dart';
import 'tone.dart';
import 'update_dialog.dart';
import '../update/update_service.dart';

/// 设置页：外观（主题 / 网格密度）、数据（统计 / 扫描 / 导入 / 补全）、
/// 网络（代理）、关于。
///
/// 之前这些散在首页 ⋮ 的底部弹层里：代理占了一个输入框的位置，清空忽略这种
/// 低频动作和「扫描」并排。收进设置页之后，首页只留扫描与设置两个入口。
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});

  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// 应用版本显示。Android 走原生 PackageManager；Windows 没有通道，
  /// 用 UpdateService 的编译期常量（与 pubspec 同步维护）。
  String _appVersion = '';

  GalleryStats? _stats;
  int? _pending;
  String _dbDir = '';
  final _proxyController = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _proxyController.dispose();
    super.dispose();
  }

  /// 关于页的版本号：Android 读 PackageManager，Windows 用编译期常量。
  Future<String> _readAppVersion() async {
    try {
      final v = await UpdateService.appVersion();
      return v.versionName;
    } catch (_) {
      return UpdateService.appVersionFallback.split('+').first;
    }
  }

  Future<void> _checkUpdate() async {
    final proxy = await widget.state.repo.setting('pixiv_proxy');
    if (!mounted) return;
    await showUpdateDialog(context, proxy: proxy);
  }

  Future<void> _load() async {
    final repo = widget.state.repo;
    final stats = await repo.stats();
    final pending = await repo.pendingMetaCount();
    final proxy = await repo.setting('pixiv_proxy') ?? '';
    final dbDir = await LightConeDb.databasePath();
    final appVersion = await _readAppVersion();
    if (!mounted) return;
    setState(() {
      _stats = stats;
      _pending = pending;
      _dbDir = dbDir;
      _appVersion = appVersion;
      // 正在输入时不要覆盖用户的光标
      if (!_proxyController.selection.isValid ||
          _proxyController.text.isEmpty) {
        _proxyController.text = proxy;
      }
    });
  }

  Future<void> _run(
    Future<String> Function() action, {
    bool rebindSettings = false,
  }) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final message = await action();
    if (!mounted) return;
    if (rebindSettings) {
      // 导入备份换掉了数据仓：设置对象要指向新库，否则写设置会撞已关闭的连接
      AppSettingsScope.of(context).attach(widget.state.repo);
    }
    setState(() => _busy = false);
    messenger.showSnackBar(SnackBar(content: Text(message)));
    await _load();
  }

  Future<bool> _confirm({
    required String title,
    required String content,
    required String okLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(okLabel),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _saveProxy() async {
    await widget.state.repo.setSetting(
      'pixiv_proxy',
      _proxyController.text.trim(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('代理已保存（与桌面端共用同一设置）')));
  }

  Future<void> _changeRoot() async {
    // Android 走应用内目录树（避开 SAF + 自动点击器）；桌面走系统文件夹对话框。
    final picked = await showDirectoryPicker(
      context,
      initialPath: widget.state.repo.libraryRoot,
    );
    if (picked == null || !mounted) return;
    final name = pickedDirectoryName(picked);
    final ok = await _confirm(
      title: '切换到「$name」？',
      content:
          '会在 $picked 建立/迁移图库；不在这个目录下的图片索引会被清掉'
          '（磁盘上的原图不会被删）。',
      okLabel: '切换',
    );
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await widget.state.repo.setLibraryRoot(picked, name: name);
    widget.state.bumpData();
    messenger.showSnackBar(const SnackBar(content: Text('目录已切换，点「扫描图库」把图收进来')));
    await _load();
  }

  /// 按画师整理根目录散文件：先算计划给确认框，再让原生层移动。
  Future<void> _organizeByArtist() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    OrganizePlan plan;
    try {
      plan = await widget.state.buildOrganizePlan();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text('读取目录失败：$e')));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (plan.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('根目录没有散落的 {pid}_p{n} 文件')),
      );
      return;
    }
    final theme = Theme.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('按画师整理目录？'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                plan.moves.isEmpty
                    ? '没有可自动整理的文件（缺少画师元数据）'
                    : '将把根目录的 ${plan.moves.length} 个文件移进对应画师文件夹：',
              ),
              if (plan.moves.isNotEmpty) ...[
                const SizedBox(height: 8),
                for (final move in plan.moves.take(8))
                  Text(
                    '${move.name} → ${move.folder}/',
                    style: theme.textTheme.bodySmall,
                  ),
                if (plan.moves.length > 8)
                  Text(
                    '… 共 ${plan.moves.length} 个文件',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
              if (plan.skipped.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '跳过 ${plan.skipped.length} 个（缺画师元数据）：'
                  '${plan.skipped.map((s) => s.name).join('、')}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                '仅根目录顶层文件参与；整理前会把数据库备份到「下载」，'
                '系统会弹一次写入授权。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: plan.moves.isEmpty
                ? null
                : () => Navigator.pop(context, true),
            child: const Text('开始整理'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => widget.state.applyOrganizeByArtist(plan));
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsScope.of(context);
    final pending = _pending;
    final stats = _stats;
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
            children: [
              _Section(
                title: '外观',
                children: [
                  _ThemePicker(settings: settings),
                  const Divider(height: 1),
                  _PalettePicker(settings: settings),
                  const Divider(height: 1),
                  _ColumnPicker(settings: settings),
                  const Divider(height: 1),
                  SwitchListTile(
                    value: settings.blurR18,
                    onChanged: (value) => settings.setBlurR18(value),
                    title: const Text('模糊 R-18 封面'),
                    subtitle: const Text('只在网格里打码，点进详情正常显示'),
                  ),
                  SwitchListTile(
                    value: settings.glassEffect,
                    onChanged: (value) => settings.setGlassEffect(value),
                    title: const Text('毛玻璃效果'),
                    subtitle: const Text('底部导航 / 搜索框 / 看图顶栏使用玻璃背景，低端机可关闭'),
                  ),
                ],
              ),
              _Section(
                title: '数据',
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: stats == null
                        ? const Text('统计中…')
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _StatPill(label: '图片', value: stats.images),
                              _StatPill(label: '作品', value: stats.artworks),
                              _StatPill(label: '页', value: stats.pages),
                              _StatPill(label: '画师', value: stats.artists),
                              _StatPill(label: '标签', value: stats.tags),
                              _StatPill(label: '元数据', value: stats.meta),
                              _StatPill(label: '收藏', value: stats.favorites),
                            ],
                          ),
                  ),
                  const Divider(height: 1),
                  _InfoBlock(
                    icon: Icons.folder_outlined,
                    title: '图库目录',
                    value: widget.state.repo.libraryRoot,
                  ),
                  ListTile(
                    leading: const Icon(Icons.drive_file_move_outline),
                    title: const Text('更换图库目录'),
                    subtitle: const Text('换目录会清掉不在新目录下的索引（原图不动）'),
                    enabled: !_busy,
                    onTap: _changeRoot,
                  ),
                  ListTile(
                    leading: const Icon(Icons.refresh),
                    title: const Text('扫描图库'),
                    subtitle: const Text('按当前目录增量扫描'),
                    enabled: !_busy,
                    onTap: () => _run(widget.state.scanAll),
                  ),
                  if (Platform.isAndroid)
                    ListTile(
                      leading: const Icon(Icons.drive_file_move_outline),
                      title: const Text('按画师整理目录'),
                      subtitle: const Text(
                        '把根目录散落的 {pid}_p{n} 文件移进「画师名_UID」文件夹（先确认）',
                      ),
                      enabled: !_busy,
                      onTap: _organizeByArtist,
                    ),
                  SwitchListTile(
                    secondary: const Icon(Icons.auto_awesome_outlined),
                    value: settings.autoMeta,
                    onChanged: (value) => settings.setAutoMeta(value),
                    title: const Text('启动时自动补全新作品'),
                    subtitle: const Text(
                      '打开软件后增量扫描当前目录，最多补 50 条元数据；需要能访问 Pixiv',
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.swap_horiz),
                    title: const Text('导出元数据包'),
                    subtitle: const Text(
                      '标题/标签/画师/AI/收藏评分/标签画廊；双端互传，不含原图与索引路径',
                    ),
                    enabled: !_busy,
                    onTap: () => _run(widget.state.exportMetadataPack),
                  ),
                  ListTile(
                    leading: const Icon(Icons.input),
                    title: const Text('导入元数据包'),
                    subtitle: const Text('合并另一端的元数据，不动本机作品索引与原图'),
                    enabled: !_busy,
                    onTap: () => _run(widget.state.importMetadataPack),
                  ),
                  ListTile(
                    leading: const Icon(Icons.merge_type),
                    title: Text(
                      Platform.isWindows ? '从 LightCone 备份补元数据' : '从桌面备份补元数据',
                    ),
                    subtitle: Text(
                      Platform.isWindows
                          ? '选 Tauri 的 gallery.db 或手机导出的 lightcone-*.db，合并标题/标签/画师/AI/收藏评分'
                          : '只搬元数据，不换索引（免联网）',
                    ),
                    enabled: !_busy,
                    onTap: () => _run(widget.state.importMetadataFromBackup),
                  ),
                  ListTile(
                    leading: const Icon(Icons.cloud_download_outlined),
                    title: const Text('补全 Pixiv 元数据'),
                    subtitle: pending == null
                        ? const Text('统计中…')
                        : Text(
                            pending == 0 ? '全部作品都有元数据了' : '$pending 个 PID 待补全',
                          ),
                    onTap: () async {
                      await showMetaSheet(context, widget.state);
                      if (mounted) await _load();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.file_upload_outlined),
                    title: const Text('导入索引备份'),
                    subtitle: const Text('整库替换；.lcbak 含画师头像，旧 .db 不含'),
                    enabled: !_busy,
                    onTap: () async {
                      final ok = await _confirm(
                        title: '替换本机索引？',
                        content:
                            '会把本机全部图片 / 作品索引换成备份里的内容。'
                            '备份里的路径来自原机器，换机器后需要重新扫描才能显示图片。'
                            '\n\n'
                            '收藏、评分与忽略名单也会被覆盖。',
                        okLabel: '替换',
                      );
                      if (!ok) return;
                      await _run(
                        widget.state.importBackup,
                        rebindSettings: true,
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.file_download_outlined),
                    title: const Text('导出完整备份'),
                    subtitle: const Text('索引数据库 + 画师头像，换机后不用重新下载头像'),
                    enabled: !_busy,
                    onTap: () => _run(widget.state.exportBackup),
                  ),
                  ListTile(
                    leading: const Icon(Icons.visibility_off_outlined),
                    title: Text(
                      '清空忽略名单${stats == null ? '' : '（${stats.ignored}）'}',
                    ),
                    subtitle: const Text('移出的条目会重新参与扫描'),
                    enabled: !_busy && (stats?.ignored ?? 0) > 0,
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final ok = await _confirm(
                        title: '清空忽略名单？',
                        content: '被移出作品库的条目会重新出现在扫描结果里。',
                        okLabel: '清空',
                      );
                      if (!ok) return;
                      await widget.state.repo.clearIgnored();
                      widget.state.bumpData();
                      if (!mounted) return;
                      messenger.showSnackBar(
                        const SnackBar(content: Text('忽略名单已清空')),
                      );
                      await _load();
                    },
                  ),
                ],
              ),
              _Section(
                title: '网络',
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          controller: _proxyController,
                          decoration: const InputDecoration(
                            labelText: 'Pixiv 代理（可选）',
                            hintText: 'http://192.168.x.x:7897',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          Platform.isAndroid
                              ? '127.0.0.1 在手机上指向手机自己，会按直连处理；'
                                    '要用电脑的代理请填电脑局域网 IP，并允许局域网连接。'
                              : '桌面端可直接填本机代理，例如 http://127.0.0.1:7897。',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            onPressed: _saveProxy,
                            child: const Text('保存代理'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _Section(
                title: '关于',
                children: [
                  ListTile(
                    leading: const SizedBox(
                      width: 40,
                      height: 40,
                      child: LightConeMark(size: 40, glow: false),
                    ),
                    title: const Text('光锥图库 · Flutter 版'),
                    subtitle: Text(
                      '版本 ${_appVersion.isEmpty ? UpdateService.appVersionFallback.split('+').first : _appVersion} · 索引 schema v12\n'
                      '与桌面端共用同一套表结构',
                    ),
                    isThreeLine: true,
                  ),
                  // 检查更新两端都开放：Android 下完拉安装器，Windows 下完
                  // 打开「下载」文件夹让用户自己解压替换。
                  ListTile(
                    leading: const Icon(Icons.system_update_alt),
                    title: const Text('检查更新'),
                    subtitle: Text(
                      _appVersion.isEmpty
                          ? '从 GitHub Releases 获取最新版'
                          : '当前版本 $_appVersion',
                    ),
                    onTap: _checkUpdate,
                  ),
                  _InfoBlock(
                    icon: Icons.storage_outlined,
                    title: '数据库',
                    value: _dbDir,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 路径类的信息块：不用 ListTile —— 长路径会换行，ListTile 的固定行高会溢出。
///
/// 路径用普通 Text + 右侧复制按钮，不再用 SelectableText：长按弹系统复制菜单
/// 在设置页里很突兀，而且和别处的长按手势不一致；点按钮复制更明确。
class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.icon,
    required this.title,
    required this.value,
  });

  final IconData icon;
  final String title;
  final String value;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('已复制$title')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFamily: Platform.isWindows ? 'Consolas' : 'monospace',
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            tooltip: '复制$title',
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy_outlined),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 18, 8, 8),
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        // 不用 Card：Material 的 elevation 阴影半径固定、压不出
        // 「0 8px 24px 6%」这种柔和投影，而浅色主题的分层全靠它。
        Container(
          decoration: softCardDecoration(context),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$value',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          const SizedBox(width: 4),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('主题', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('跟随系统')),
                ButtonSegment(value: ThemeMode.dark, label: Text('深色')),
                ButtonSegment(value: ThemeMode.light, label: Text('浅色')),
              ],
              selected: {settings.themeMode},
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onSelectionChanged: (value) => settings.setThemeMode(value.first),
            ),
          ),
        ],
      ),
    );
  }
}

class _PalettePicker extends StatelessWidget {
  const _PalettePicker({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('配色', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(
            '九套取自桌面版，每套明暗各一组色阶；点色点即换',
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.tones.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            // 每个色块比原来宽 10px：`COLD FRONT` 是九套里唯一放不下的
            // 英文名，原来被切成 `COLD`，还因为右半边被裁而看着像偏左。
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final palette in kThemePalettes)
                _PaletteSwatch(
                  palette: palette,
                  selected: settings.palette.seed == palette.seed,
                  onTap: () => settings.setPalette(palette),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final ThemePalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tones = context.tones;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: SizedBox(
        width: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.seed,
                  border: Border.all(
                    color: selected ? tones.fg : tones.hair,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 18, color: Colors.black87)
                    : null,
              ),
              const SizedBox(height: 5),
              // 中文在上、英文代号在下：用户认的是颜色和中文名，
              // 英文留着是因为 Tauri 桌面版和主题文件都按它叫。
              Text(
                palette.displayName,
                maxLines: 1,
                textAlign: TextAlign.center,
                softWrap: false,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? tones.accent : tones.fgSoft,
                ),
              ),
              Text(
                palette.name,
                maxLines: 1,
                textAlign: TextAlign.center,
                softWrap: false,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 8,
                  height: 1.3,
                  letterSpacing: 0.2,
                  color: tones.mark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ColumnPicker extends StatelessWidget {
  const _ColumnPicker({required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('网格列数', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(
            '自动按屏宽排（约 3 列）；作品库瀑布流同此设置',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('自动')),
                ButtonSegment(value: 2, label: Text('2')),
                ButtonSegment(value: 3, label: Text('3')),
                ButtonSegment(value: 4, label: Text('4')),
                ButtonSegment(value: 5, label: Text('5')),
              ],
              selected: {settings.gridColumns},
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              onSelectionChanged: (value) =>
                  settings.setGridColumns(value.first),
            ),
          ),
        ],
      ),
    );
  }
}

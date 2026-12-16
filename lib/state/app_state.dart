import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:path/path.dart' as p;

import '../data/backup_bundle.dart';
import '../data/color_backfill.dart';
import '../data/db.dart';
import '../data/organize.dart';
import '../data/repository.dart';
import '../media/media_channel.dart';
import '../pixiv/pixiv_client.dart';

/// 应用级状态：权限、扫描、导入、数据版本。
///
/// 「数据版本」是刷新信号：扫描 / 导入完成后 +1，各屏监听后重拉第一页
/// （Flutter 用 IndexedStack 保活四个 tab，不通知就会显示旧数据 —— 和 Kotlin
/// 版真机撞到的是同一个问题）。
class AppState extends ChangeNotifier {
  AppState(this.repo);

  Repository repo;
  int dataVersion = 0;
  bool hasPermission = false;
  bool permissionAsked = false;
  bool scanning = false;
  String? scanMessage;

  /// 元数据补全的互斥锁：启动自动补全 / 手动面板不能同时跑。
  bool _metaBusy = false;
  bool get metaBusy => _metaBusy;

  Future<void> ensurePermission() async {
    hasPermission = await MediaChannel.hasPermission();
    notifyListeners();
    if (!hasPermission && !permissionAsked) {
      permissionAsked = true;
      hasPermission = await MediaChannel.requestPermission();
      notifyListeners();
    }
  }

  void bumpData() {
    dataVersion++;
    notifyListeners();
  }

  /// 扫描：一次 MediaStore 枚举，作品库与 pixez 图库同时增量入库。
  Future<String> scanAll() async {
    if (scanning) return '正在扫描，请稍候';
    if (!hasPermission) {
      await ensurePermission();
      if (!hasPermission) return '没有图片权限，无法扫描';
    }
    scanning = true;
    scanMessage = Platform.isAndroid ? '读取 MediaStore…' : '读取图库目录…';
    notifyListeners();
    try {
      final root = repo.libraryRoot;
      if (root.isEmpty) return '还没有选择图库目录';
      final known = await repo.imageSizeHints();
      final rows = await MediaChannel.listImages(root: root, known: known);
      scanMessage = '入库（${rows.length} 张）…';
      notifyListeners();
      final artworks = await repo.scanArtworks(rows);
      final library = await repo.ensurePhoneLibrary();
      final gallery = await repo.scanLibrary(library, rows);
      bumpData();
      // 新入库的图排队补主色调（内部有互斥锁，重复踢没副作用）。
      kickColorBackfill();
      return '作品库新入库 ${artworks.inserted}（已在库 ${artworks.duplicates}）；'
          '图库新增 ${gallery.inserted}（未变 ${gallery.duplicates}）';
    } catch (e) {
      return '扫描失败：$e';
    } finally {
      scanning = false;
      scanMessage = null;
      notifyListeners();
    }
  }

  /// 主色调补算的踢脚：扫描完成后与启动时各调一次。
  /// `ColorBackfill` 内部有互斥锁，重复调用安全；fire-and-forget。
  void kickColorBackfill() {
    unawaited(ColorBackfill.runAll(repo.db));
  }

  /// 导入备份：SAF 选文件 → 校验 → 换库 → 还原画师头像。
  ///
  /// 同时认两种格式：新的 `.lcbak`（zip，含头像）和旧的裸 `.db`
  /// （桌面端导出的、以及本应用 1.2.2 之前导的，都不含头像）。
  Future<String> importBackup() async {
    final path = await MediaChannel.pickBackup();
    if (path == null) return '已取消';
    Directory? tempDir;
    try {
      final picked = File(path);

      if (await BackupBundle.looksLikeZip(picked)) {
        final unpacked = await BackupBundle.unpack(picked);
        tempDir = unpacked.tempDir;

        final error = await LightConeDb.validateBackup(unpacked.dbFile.path);
        if (error != null) return error;

        final newDb = await LightConeDb.replaceWith(unpacked.dbFile.path);
        repo = Repository(newDb);
        final restored = await BackupBundle.restoreAvatars(
          Directory(p.join(unpacked.tempDir.path, 'artist_avatars')),
        );
        bumpData();
        return unpacked.avatarCount == 0
            ? '导入完成（这个包里没有画师头像）'
            : '导入完成（恢复画师头像 $restored 个）';
      }

      // 旧的裸 .db
      final error = await LightConeDb.validateBackup(path);
      if (error != null) return error;
      final newDb = await LightConeDb.replaceWith(path);
      repo = Repository(newDb);
      bumpData();
      return '导入完成（旧格式备份，不含画师头像）';
    } catch (e) {
      return '导入失败：$e';
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
      try {
        await tempDir?.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// 从桌面备份**只合并元数据**：标题 / 画师 / 标签，不动本机索引。
  /// 比联网抓几千条快得多（桌面已经攒了四千多条）。
  Future<String> importMetadataFromBackup() async {
    final path = await MediaChannel.pickBackup();
    if (path == null) return '已取消';
    try {
      final result = await repo.importMetadataOnly(path);
      bumpData();
      return '已合并：元数据 ${result['total']} 条 · 收藏 ${result['favorites']} 件 · '
          '剩余待补全 ${result['pending']}';
    } catch (e) {
      return '合并元数据失败：$e';
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  /// 导出完整备份：WAL 并回主库 → 打包（数据库 + 画师头像）→ 选保存位置。
  ///
  /// 产出的 `.lcbak` 是个 zip。之所以不再直接给裸 .db：画师头像存在
  /// `artist_avatars/` 目录里（不在 artists 表），不一起打包的话换机 / 重装
  /// 后头像全没，得联网重下一千多张。
  ///
  /// 不用 `VACUUM INTO`：Android 8 的 SQLite 才 3.19，没有那条语法（3.27 才有）。
  Future<String> exportBackup() async {
    final stamp = DateTime.now();
    final date =
        '${stamp.year}'
        '${stamp.month.toString().padLeft(2, '0')}'
        '${stamp.day.toString().padLeft(2, '0')}';
    BackupPack? packed;
    try {
      await repo.db.execute('PRAGMA wal_checkpoint(FULL)');
      packed = await BackupBundle.pack(repo.db.path);
      final saved = await MediaChannel.exportBackup(
        packed.file.path,
        'lightcone-$date.${BackupBundle.extension}',
      );
      return saved == null ? '已取消导出' : '已导出（${packed.summary}）';
    } catch (e) {
      return '导出失败：$e';
    } finally {
      try {
        await packed?.file.delete();
      } catch (_) {}
    }
  }

  /// 导出「元数据包」：双端互传，不含原图与索引路径。
  Future<String> exportMetadataPack() async {
    final stamp = DateTime.now();
    final temp = File(
      '${Directory.systemTemp.path}/lightcone-meta-'
      '${stamp.millisecondsSinceEpoch}.db',
    );
    try {
      await repo.exportMetadataPack(temp.path);
      final date =
          '${stamp.year}'
          '${stamp.month.toString().padLeft(2, '0')}'
          '${stamp.day.toString().padLeft(2, '0')}';
      final saved = await MediaChannel.exportBackup(
        temp.path,
        'lightcone-meta-$date.db',
      );
      return saved == null ? '已取消导出' : '已导出元数据包（$saved）';
    } catch (e) {
      return '导出元数据包失败：$e';
    } finally {
      try {
        await temp.delete();
      } catch (_) {}
    }
  }

  /// 导入另一端导出的元数据包：只合并元数据，不动本机索引。
  Future<String> importMetadataPack() async {
    final path = await MediaChannel.pickBackup();
    if (path == null) return '已取消';
    try {
      final result = await repo.importMetadataPack(path);
      bumpData();
      return '元数据包导入完成：元数据 ${result['meta']} · 标签 ${result['tags']} · '
          'AI 标记 ${result['ai']} · 收藏/评分 ${result['favorites']} · '
          '画廊 ${result['galleries']}';
    } catch (e) {
      return '导入元数据包失败：$e';
    } finally {
      try {
        await File(path).delete();
      } catch (_) {}
    }
  }

  /// 规划「按画师整理目录」：读 MediaStore 顶层散文件 + 本地画师元数据。
  Future<OrganizePlan> buildOrganizePlan() async {
    final root = repo.libraryRoot;
    final rootRelative = rootedRelativePath(root);
    if (rootRelative == null) {
      return OrganizePlan(
        rootPath: root,
        rootRelative: '',
        moves: const [],
        skipped: const [],
      );
    }
    final rows = await MediaChannel.listImages(root: root);
    final pids = <String>{};
    for (final row in rows) {
      if (row.relativePath != rootRelative) continue;
      final pid = pidFromPixezFile(row.name);
      if (pid != null) pids.add(pid);
    }
    final meta = await repo.artistRefsForPids(pids);
    return planOrganizeByArtist(rootPath: root, rows: rows, meta: meta);
  }

  /// 执行「按画师整理目录」：原生移动 + 同步数据库路径 + 刷新。
  Future<String> applyOrganizeByArtist(OrganizePlan plan) async {
    if (plan.moves.isEmpty) return '没有可以整理的散落文件';
    try {
      await repo.db.execute('PRAGMA wal_checkpoint(FULL)');
    } catch (_) {}
    final outcome = await MediaChannel.organizeByArtist(
      root: plan.rootPath,
      rootRelative: plan.rootRelative,
      moves: plan.moves,
      dbBackupPath: repo.db.path,
    );
    if (outcome.unsupported) return '当前平台不支持整理目录（需要 Android 11+）';
    if (outcome.cancelled) return '已取消，未改动任何文件';
    if (outcome.moved.isEmpty) {
      final reason =
          outcome.error ??
          (outcome.failed.isNotEmpty ? outcome.failed.first.reason : '未知原因');
      return '整理失败：$reason';
    }
    final moved = [
      for (final m in outcome.moved)
        if (m.fromPath.isNotEmpty && m.toPath.isNotEmpty)
          (from: m.fromPath, to: m.toPath),
    ];
    await repo.applyMovedPaths(moved);
    bumpData();
    final buffer = StringBuffer('已按画师整理 ${outcome.moved.length} 个文件');
    if (outcome.failed.isNotEmpty) {
      buffer.write('，失败 ${outcome.failed.length} 个');
    }
    if (outcome.dbBackup != null && outcome.dbBackup!.isNotEmpty) {
      buffer.write('；数据库快照 ${outcome.dbBackup}');
    }
    if (outcome.manifest != null && outcome.manifest!.isNotEmpty) {
      buffer.write('；回滚清单 ${outcome.manifest}');
    }
    return buffer.toString();
  }

  /// 补全元数据：一批接一批跑，直到没有待补全 / 叫停 / 撞限流。
  /// [maxCount] 用于启动自动补全 —— 只跑一小批，别让用户等一小时。
  Future<String> fetchMeta({
    required bool Function() isStopped,
    ValueChanged<MetaBatch>? onBatch,
    void Function(int processed, int total)? onProgress,
    int? maxCount,
  }) async {
    if (_metaBusy) return '正在补全，请稍候';
    _metaBusy = true;
    try {
      // build 内部会把桌面回环地址规范化为「不走代理」；这里再预检一次，
      // 代理握手失败时自动切直连（桌面 TUN 场景）。
      final proxy = await repo.setting('pixiv_proxy');
      final effective = await PixivClient.resolveProxy(proxy);
      final dio = PixivClient.build(effective);
      var done = 0;
      var fetched = 0, failed = 0;
      String? lastError;
      while (!isStopped()) {
        final remaining = await repo.pendingMetaCount();
        if (remaining == 0) break;
        final batch = await PixivClient.fetchBatch(
          repo,
          dio,
          limit: 50,
          overallDone: done,
          watchStop: isStopped,
          onProgress: onProgress,
        );
        done += batch.fetched + batch.missing + batch.failed;
        fetched += batch.fetched;
        failed += batch.failed;
        lastError = batch.lastError ?? lastError;
        onBatch?.call(batch);
        if (batch.aborted) break;
        if (maxCount != null && done >= maxCount) break;
      }
      bumpData();
      return lastError == null
          ? '补全结束：成功 $fetched · 失败 $failed'
          : '补全结束：成功 $fetched · 失败 $failed · $lastError';
    } finally {
      _metaBusy = false;
    }
  }

  /// 启动时：静默增量扫描当前图库目录，发现缺元数据的新作品就补一小批。
  ///
  /// 返回一条给用户看的轻量提示；null = 没新东西/权限没给/正在手动补全。
  Future<String?> autoSyncOnLaunch({bool enabled = true}) async {
    if (!enabled || _metaBusy) return null;
    await ensurePermission();
    if (!hasPermission) return null;
    await scanAll();
    final pending = await repo.pendingMetaCount();
    if (pending == 0) return null;
    final proxy = await repo.setting('pixiv_proxy');
    final effective = await PixivClient.resolveProxy(proxy);
    if (effective != null && !await PixivClient.probePixiv(effective)) {
      return '检测到 $pending 部作品缺元数据，暂时连不上 Pixiv（联网后可手动补全）';
    }
    var fetched = 0;
    await fetchMeta(
      isStopped: () => false,
      maxCount: 50,
      onBatch: (batch) => fetched += batch.fetched,
    );
    final left = await repo.pendingMetaCount();
    if (left == 0) {
      return fetched > 0 ? '已补全 $fetched 部作品' : '缺元数据的作品已处理（已删除 / 无结果）';
    }
    if (fetched == 0) {
      return '检测到 $left 部作品缺元数据，这次没补上（看看代理 / 网络）';
    }
    return '已补全 $fetched 部作品，还有 $left 部下次启动继续';
  }

  /// 回填老作品的 Pixiv AI 标记（`illustAIType`）。
  ///
  /// 只写私有表 `illust_ai`，不动标题/标签；老元数据没有这个字段，
  /// 所以只能逐条打 `/ajax/illust/{pid}`。限流语义与补全元数据一致，
  /// 可停可续：成功/无作品会落行，失败的不落，下次接着补。
  Future<String> fetchAiTypes({
    required bool Function() isStopped,
    void Function(int processed, int total)? onProgress,
  }) async {
    final total = await repo.pendingAiCount();
    if (total == 0) return 'AI 标记已经是全的';
    final proxy = await repo.setting('pixiv_proxy');
    final effective = await PixivClient.resolveProxy(proxy);
    final dio = PixivClient.build(effective);
    var done = 0, fetched = 0, missing = 0, failed = 0, consecutive = 0;
    var stopped = false;
    String? lastError;
    while (!isStopped()) {
      final pids = await repo.pendingAiPids(50);
      if (pids.isEmpty) break;
      for (var i = 0; i < pids.length; i++) {
        if (isStopped()) {
          stopped = true;
          break;
        }
        final outcome = await PixivClient.fetchIllust(dio, pids[i]);
        var halt = false;
        switch (outcome) {
          case FetchFetched(:final meta):
            await repo.storeAiType(meta.pid, meta.aiType);
            fetched++;
            consecutive = 0;
          case FetchMissing():
            // 作品没了：记 0，别每轮都重试
            await repo.storeAiType(pids[i], 0);
            missing++;
            consecutive = 0;
          case FetchRateLimited(:final reason):
            failed++;
            lastError = reason;
            halt = true;
          case FetchFailed(:final reason):
            failed++;
            lastError = reason;
            consecutive++;
        }
        done++;
        onProgress?.call(done, total);
        if (halt) {
          stopped = true;
          break;
        }
        if (consecutive >= PixivClient.maxConsecutiveFailures) {
          stopped = true;
          break;
        }
        if (i != pids.length - 1) {
          await _stopAwareDelay(
            done % PixivClient.cooldownEvery == 0
                ? PixivClient.cooldown
                : PixivClient.requestInterval,
            isStopped,
          );
        }
      }
      if (stopped) break;
    }
    bumpData();
    final summary = 'AI 标记：成功 $fetched · 无作品 $missing · 失败 $failed';
    final suffix = [
      if (stopped) '已停止',
      ?lastError,
    ].whereType<String>().join(' · ');
    return suffix.isEmpty ? summary : '$summary · $suffix';
  }

  /// 30s 冷却时也能及时响应「停止」。
  Future<void> _stopAwareDelay(
    Duration total,
    bool Function() isStopped,
  ) async {
    var left = total.inMilliseconds;
    while (left > 0) {
      if (isStopped()) return;
      final step = left < 100 ? left : 100;
      await Future<void>.delayed(Duration(milliseconds: step));
      left -= step;
    }
  }
}

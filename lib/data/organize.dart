import 'models.dart';

/// 按画师整理图库目录：把根目录顶层散落的 `{pid}_p{n}` 文件，按本地元数据
/// 移进 `画师名_UID/` 子目录（与 pixez 自己建的画师目录同款命名）。
///
/// 这里只做**规划**（纯函数、可测）：哪些文件要移动、移到哪个目录、
/// 哪些缺元数据要跳过。真正的移动在原生层用 MediaStore 改 RELATIVE_PATH，
/// 移动成功后再由 App 更新数据库路径。

/// 根目录绝对路径 → 相对主存储根的路径（如 `Pictures/pixez`）。
/// 不认识的根（非主存储、外置卡）返回 null —— 不硬猜，避免整理错卷。
String? rootedRelativePath(String rootPath) {
  var r = rootPath.trim();
  while (r.length > 1 && r.endsWith('/')) {
    r = r.substring(0, r.length - 1);
  }
  for (final prefix in const ['/storage/emulated/0/', '/sdcard/']) {
    if (r.startsWith(prefix) && r.length > prefix.length) {
      return r.substring(prefix.length);
    }
  }
  return null;
}

/// pixez 落盘文件名：`{pid}_p{n}.{ext}`。
final RegExp kPixezFilePattern = RegExp(r'^(\d+)_p(\d+)\.[A-Za-z0-9]+$');

String? pidFromPixezFile(String name) =>
    kPixezFilePattern.firstMatch(name)?.group(1);

/// 文件夹名里的非法字符（`/ \ : * ? " < > |` 与控制字符）换成 `_`，限制长度。
///
/// 保留空格（现有目录 `Siya Ho_5474262` 就是带空格的），去掉首尾空白与点；
/// 60 个字符上限保证 UTF-8 字节数 + `_UID` 不超过 255 字节上限。
String sanitizeArtistFolderPart(String raw) {
  var s = raw.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  while (s.endsWith('.')) {
    s = s.substring(0, s.length - 1);
  }
  s = s.trim();
  if (s.isEmpty) return 'artist';
  final runes = s.runes.toList();
  if (runes.length > 60) s = String.fromCharCodes(runes.take(60));
  return s;
}

/// 目标画师文件夹名。
///
/// 优先复用库里已有的 `*_UID` 目录（画师改过名也不新建重复夹），否则生成
/// `清理后的名字_UID`。UID 为空返回 null（无法保证唯一，跳过该文件）。
String? artistFolderFor({
  required String? artistName,
  required String? artistUid,
  required Iterable<String> existingFolders,
}) {
  final uid = (artistUid ?? '').trim();
  if (uid.isEmpty) return null;
  final suffix = '_$uid';
  for (final folder in existingFolders) {
    if (folder.length > suffix.length && folder.endsWith(suffix)) {
      return folder;
    }
  }
  final name = sanitizeArtistFolderPart((artistName ?? '').trim());
  return '$name$suffix';
}

/// 一个待移动的文件（到原生层执行）。
class OrganizeMove {
  OrganizeMove({
    required this.mediaId,
    required this.name,
    required this.pid,
    required this.sourceRelativePath,
    required this.folder,
    required this.artistName,
    required this.artistUid,
  });

  /// MediaStore 行号（`MediaImageDto.id`）。
  final int mediaId;
  final String name;
  final String pid;

  /// 根相对路径（如 `Pictures/pixez`）。
  final String sourceRelativePath;

  /// 目标子目录名（`画师名_UID`）。
  final String folder;
  final String artistName;
  final String artistUid;

  String get targetRelativePath => '$sourceRelativePath/$folder/$name';
}

/// 缺元数据/缺画师信息而跳过的文件。
class OrganizeSkip {
  OrganizeSkip({required this.name, required this.pid, required this.reason});

  final String name;
  final String pid;
  final String reason;
}

/// 一次整理的计划（确认框展示 + 执行移动用）。
class OrganizePlan {
  OrganizePlan({
    required this.rootPath,
    required this.rootRelative,
    required this.moves,
    required this.skipped,
  });

  final String rootPath;
  final String rootRelative;
  final List<OrganizeMove> moves;
  final List<OrganizeSkip> skipped;

  bool get isEmpty => moves.isEmpty && skipped.isEmpty;
}

/// 从 MediaStore 行（全量）与本地元数据算出整理计划。
///
/// - 只收根目录**顶层**的 `{pid}_p{n}.{ext}` 文件（子目录里的不动）
/// - 有 `artist_name + artist_uid` 的进 `moves`，否则进 `skipped`
/// - 已有 `*_UID` 子目录直接复用
OrganizePlan planOrganizeByArtist({
  required String rootPath,
  required List<MediaImageDto> rows,
  required Map<String, ({String? name, String? uid})> meta,
}) {
  final root = rootPath.trim().replaceFirst(RegExp(r'/+$'), '');
  final rootRelative = rootedRelativePath(root);
  if (rootRelative == null) {
    return OrganizePlan(
      rootPath: root,
      rootRelative: '',
      moves: const [],
      skipped: const [],
    );
  }

  // 根下已有的一级子目录名（画师目录 + 其他目录都算「已存在」）。
  final existingFolders = <String>{};
  for (final row in rows) {
    final rel = row.relativePath;
    if (rel.startsWith('$rootRelative/')) {
      final rest = rel.substring(rootRelative.length + 1);
      final first = rest.split('/').first;
      if (first.isNotEmpty) existingFolders.add(first);
    }
  }

  final moves = <OrganizeMove>[];
  final skipped = <OrganizeSkip>[];
  for (final row in rows) {
    if (row.relativePath != rootRelative) continue;
    final pid = pidFromPixezFile(row.name);
    if (pid == null) continue;
    final ref = meta[pid];
    final folder = artistFolderFor(
      artistName: ref?.name,
      artistUid: ref?.uid,
      existingFolders: existingFolders,
    );
    if (folder == null) {
      skipped.add(
        OrganizeSkip(
          name: row.name,
          pid: pid,
          reason: ref == null
              ? '缺元数据'
              : (ref.uid == null || ref.uid!.isEmpty ? '缺画师 UID' : '缺画师名'),
        ),
      );
      continue;
    }
    // 同一批里同一画师后续文件复用本次生成的目录名。
    existingFolders.add(folder);
    moves.add(
      OrganizeMove(
        mediaId: row.id,
        name: row.name,
        pid: pid,
        sourceRelativePath: rootRelative,
        folder: folder,
        artistName: ref?.name ?? '',
        artistUid: ref?.uid ?? '',
      ),
    );
  }
  moves.sort((a, b) => a.name.compareTo(b.name));
  skipped.sort((a, b) => a.name.compareTo(b.name));
  return OrganizePlan(
    rootPath: root,
    rootRelative: rootRelative,
    moves: moves,
    skipped: skipped,
  );
}

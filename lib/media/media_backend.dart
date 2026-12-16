import 'dart:typed_data';

import '../data/models.dart';
import '../data/organize.dart';

/// 选出来的图库目录（Android SAF / Windows 文件夹对话框共用）。
class PickedDirectory {
  const PickedDirectory(this.path, this.name);

  final String path;
  final String name;
}

/// 按画师整理：成功移动到新路径的一个文件。
class OrganizePathMove {
  OrganizePathMove({
    required this.id,
    required this.name,
    required this.fromPath,
    required this.toPath,
  });

  final int id;
  final String name;
  final String fromPath;
  final String toPath;
}

/// 按画师整理：移动失败的一个文件。
class OrganizeFailure {
  OrganizeFailure({required this.id, required this.name, required this.reason});

  final int id;
  final String name;
  final String reason;
}

/// 一次「按画师整理目录」的结果。
class OrganizeOutcome {
  OrganizeOutcome({
    required this.ok,
    this.cancelled = false,
    this.unsupported = false,
    this.error,
    this.moved = const [],
    this.failed = const [],
    this.dbBackup,
    this.manifest,
  });

  final bool ok;
  final bool cancelled;
  final bool unsupported;
  final String? error;
  final List<OrganizePathMove> moved;
  final List<OrganizeFailure> failed;
  final String? dbBackup;
  final String? manifest;
}

/// 平台媒体后端：Android 走 MediaStore MethodChannel，Windows 走文件系统。
///
/// 调用方只依赖 `MediaChannel` 这层静态门面；具体实现随平台切换。
abstract class MediaBackend {
  Future<bool> hasPermission();

  Future<bool> requestPermission();

  /// 扫描图库目录。Android 返回全机 MediaStore 行（由上层按根过滤）；
  /// Windows 只扫传入的根目录。[known] 是已入库文件的 size/mtime/宽高快照，
  /// Windows 用它跳过没变文件的图片头读取（首扫之后重扫只 stat）。
  Future<List<MediaImageDto>> listImages({
    String? root,
    Map<String, KnownImageSize>? known,
  });

  /// 系统缩略图；Windows MVP 返回 null，让 UI 走 FileImage 解码。
  Future<Uint8List?> thumbnail(int id, int size);

  Future<String?> pickBackup();

  Future<PickedDirectory?> pickDirectory();

  Future<String?> exportBackup(String sourcePath, String name);

  Future<bool> shareImages(
    List<String> paths, {
    String? text,
    bool asFile = false,
  });

  Future<bool> saveToGallery(String path, {String? name});

  Future<bool> setWallpaper(String path, {String target = 'home'});

  Future<bool> openUrl(String url);

  /// Windows 资源管理器定位；Android 暂不支持。
  Future<bool> revealInExplorer(List<String> paths);

  /// 按画师整理目录：把散落的文件移进画师子目录。
  ///
  /// Android 用 MediaStore 改 RELATIVE_PATH（系统会弹一次写入授权）；
  /// 其他平台默认不支持，返回 unsupported。
  Future<OrganizeOutcome> organizeByArtist({
    required String root,
    required String rootRelative,
    required List<OrganizeMove> moves,
    String? dbBackupPath,
  }) async => OrganizeOutcome(ok: false, unsupported: true);
}

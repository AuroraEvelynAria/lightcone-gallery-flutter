import 'package:flutter/services.dart';

import '../data/models.dart';
import '../data/organize.dart';
import 'media_backend.dart';

/// Android：沿用 `MediaStoreChannel.kt` 的 MethodChannel 实现。
class AndroidMediaBackend implements MediaBackend {
  static const MethodChannel _channel = MethodChannel(
    'com.lightcone.gallery/media',
  );

  @override
  Future<bool> hasPermission() async =>
      await _channel.invokeMethod<bool>('hasPermission') ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<List<MediaImageDto>> listImages({
    String? root,
    Map<String, KnownImageSize>? known,
  }) async {
    final raw = await _channel.invokeMethod<List<Object?>>('listImages');
    if (raw == null) return const [];
    return raw
        .map((item) {
          final map = (item as Map).cast<String, Object?>();
          return MediaImageDto(
            id: (map['id'] as num).toInt(),
            name: map['name'] as String? ?? '',
            relativePath: map['relativePath'] as String? ?? '',
            size: (map['size'] as num?)?.toInt() ?? 0,
            modified: (map['modified'] as num?)?.toInt() ?? 0,
            width: (map['width'] as num?)?.toInt() ?? 0,
            height: (map['height'] as num?)?.toInt() ?? 0,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<Uint8List?> thumbnail(int id, int size) async {
    try {
      return await _channel.invokeMethod<Uint8List>('thumbnail', {
        'id': id,
        'size': size,
      });
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> pickBackup() async =>
      await _channel.invokeMethod<String>('pickBackup');

  @override
  Future<PickedDirectory?> pickDirectory() async {
    final raw = await _channel.invokeMethod<Map>('pickDirectory');
    if (raw == null) return null;
    final map = raw.cast<String, Object?>();
    final path = map['path'] as String?;
    if (path == null || path.isEmpty) return null;
    return PickedDirectory(path, map['name'] as String? ?? '图库');
  }

  @override
  Future<String?> exportBackup(String sourcePath, String name) =>
      _channel.invokeMethod<String>('exportBackup', {
        'source': sourcePath,
        'name': name,
      });

  @override
  Future<bool> shareImages(
    List<String> paths, {
    String? text,
    bool asFile = false,
  }) async {
    if (paths.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>('shareImages', {
            'paths': paths,
            'text': text,
            'asFile': asFile,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> saveToGallery(String path, {String? name}) async {
    try {
      return await _channel.invokeMethod<bool>('saveToGallery', {
            'path': path,
            'name': name,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> setWallpaper(String path, {String target = 'home'}) async {
    try {
      return await _channel.invokeMethod<bool>('setWallpaper', {
            'path': path,
            'target': target,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> revealInExplorer(List<String> paths) async => false;

  @override
  Future<OrganizeOutcome> organizeByArtist({
    required String root,
    required String rootRelative,
    required List<OrganizeMove> moves,
    String? dbBackupPath,
  }) async {
    if (moves.isEmpty) return OrganizeOutcome(ok: true);
    try {
      final raw = await _channel.invokeMethod<Map>('organizeByArtist', {
        'root': root,
        'rootRelative': rootRelative,
        'moves': [
          for (final move in moves)
            {'id': move.mediaId, 'name': move.name, 'folder': move.folder},
        ],
        'dbPath': dbBackupPath,
      });
      if (raw == null) return OrganizeOutcome(ok: false, unsupported: true);
      final map = raw.cast<String, Object?>();

      final moved = <OrganizePathMove>[];
      final rawMoved = map['moved'];
      if (rawMoved is List) {
        for (final item in rawMoved) {
          if (item is! Map) continue;
          final m = item.cast<String, Object?>();
          moved.add(
            OrganizePathMove(
              id: (m['id'] as num?)?.toInt() ?? 0,
              name: '${m['name'] ?? ''}',
              fromPath: '${m['fromPath'] ?? ''}',
              toPath: '${m['toPath'] ?? ''}',
            ),
          );
        }
      }
      final failed = <OrganizeFailure>[];
      final rawFailed = map['failed'];
      if (rawFailed is List) {
        for (final item in rawFailed) {
          if (item is! Map) continue;
          final m = item.cast<String, Object?>();
          failed.add(
            OrganizeFailure(
              id: (m['id'] as num?)?.toInt() ?? 0,
              name: '${m['name'] ?? ''}',
              reason: '${m['reason'] ?? '失败'}',
            ),
          );
        }
      }
      return OrganizeOutcome(
        ok: map['ok'] == true,
        cancelled: map['cancelled'] == true,
        unsupported: map['unsupported'] == true,
        error: map['error'] as String?,
        moved: moved,
        failed: failed,
        dbBackup: map['dbBackup'] as String?,
        manifest: map['manifest'] as String?,
      );
    } on PlatformException catch (e) {
      return OrganizeOutcome(ok: false, error: e.message ?? '整理失败');
    } catch (e) {
      return OrganizeOutcome(ok: false, error: '$e');
    }
  }
}

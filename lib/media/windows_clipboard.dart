import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Windows 剪贴板放**图片文件列表**（`CF_HDROP`）—— 桌面端的「分享」。
///
/// 手机上分享是弹系统面板（`ACTION_SEND_MULTIPLE`）；桌面没有这种面板，
/// 最贴切的对应是把文件放进剪贴板：Ctrl+V 直接粘进聊天窗口、邮件、
/// 或资源管理器的任意文件夹。贴图（`CF_DIB`）反而不如文件列表通用 ——
/// 微信/QQ 收图会压缩，而文件能保住原图。
///
/// `CF_HDROP` 的载荷是 `DROPFILES` 结构（20 字节）+ 双 null 结尾的
/// UTF-16 路径列表。结构必须用 `GlobalAlloc(GMEM_MOVEABLE)` 分配 ——
/// `SetClipboardData` 成功后系统接管这块内存，调用方不许再动它。
class WindowsClipboard {
  WindowsClipboard._();

  static const _cfHdrop = 15;
  static const _gmemMoveable = 0x0002;

  /// 测试注入口：拦下真正的剪贴板写入（测试跑在 Windows host 上，
  /// 不碰真剪贴板）。
  @visibleForTesting
  static bool Function(Uint8List bytes)? putHdrop;

  /// 构造 `CF_HDROP` 的字节载荷（纯函数，测试主战场）。
  ///
  /// `DROPFILES`：`pFiles=20`（列表偏移）、`pt=(0,0)`、`fNC=0`、`fWide=1`；
  /// 后面跟每个路径的 UTF-16LE + `\0`，整体再多一个 `\0` 收尾。
  static Uint8List buildDropFiles(List<String> paths) {
    assert(paths.isNotEmpty, '空列表没有意义，调用方应该先过滤');
    final units = paths.map((s) => s.codeUnits).toList(growable: false);
    var chars = 1; // 列表结尾的额外 \0
    for (final u in units) {
      chars += u.length + 1;
    }
    final data = ByteData(20 + chars * 2);
    data.setUint32(0, 20, Endian.little); // pFiles
    // pt.x / pt.y / fNC：全 0，ByteData 默认就是。
    data.setUint32(16, 1, Endian.little); // fWide = TRUE
    var offset = 20;
    for (final u in units) {
      for (var i = 0; i < u.length; i++) {
        data.setUint16(offset, u[i], Endian.little);
        offset += 2;
      }
      data.setUint16(offset, 0, Endian.little); // 路径之间的 \0
      offset += 2;
    }
    data.setUint16(offset, 0, Endian.little); // 列表收尾的第二个 \0
    return data.buffer.asUint8List();
  }

  /// 把 [paths] 里真实存在的文件复制进剪贴板。全部不存在时返回 false。
  static Future<bool> copyFiles(List<String> paths) async {
    if (!Platform.isWindows || paths.isEmpty) return false;
    final existing = <String>[];
    for (final path in paths) {
      try {
        if (await File(path).exists()) existing.add(path);
      } catch (_) {
        // 不可访问的路径当不存在，不连累其他文件。
      }
    }
    if (existing.isEmpty) return false;
    final invoke = putHdrop ?? _putHdropNative;
    return invoke(buildDropFiles(existing));
  }

  static bool _putHdropNative(Uint8List bytes) {
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final alloc = kernel32
        .lookupFunction<
          IntPtr Function(Uint32, IntPtr),
          int Function(int, int)
        >('GlobalAlloc');
    final lock = kernel32
        .lookupFunction<IntPtr Function(IntPtr), int Function(int)>(
          'GlobalLock',
        );
    final unlock = kernel32
        .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
          'GlobalUnlock',
        );
    final free = kernel32
        .lookupFunction<
          IntPtr Function(Uint32, IntPtr),
          int Function(int, int)
        >('GlobalFree');

    final user32 = DynamicLibrary.open('user32.dll');
    final open = user32
        .lookupFunction<Int32 Function(IntPtr), int Function(int)>(
          'OpenClipboard',
        );
    final empty = user32.lookupFunction<Int32 Function(), int Function()>(
      'EmptyClipboard',
    );
    final close = user32.lookupFunction<Int32 Function(), int Function()>(
      'CloseClipboard',
    );

    final hGlobal = alloc(_gmemMoveable, bytes.length);
    if (hGlobal == 0) return false;
    var locked = lock(hGlobal);
    if (locked == 0) {
      free(0, hGlobal);
      return false;
    }
    try {
      Pointer.fromAddress(locked)
          .cast<Uint8>()
          .asTypedList(bytes.length)
          .setAll(0, bytes);
    } finally {
      unlock(hGlobal);
    }

    if (open(0) == 0) {
      free(0, hGlobal);
      return false;
    }
    try {
      if (empty() == 0) return false;
      final user32Set = user32
          .lookupFunction<
            IntPtr Function(Uint32, IntPtr),
            int Function(int, int)
          >('SetClipboardData');
      if (user32Set(_cfHdrop, hGlobal) == 0) {
        // 系统没收下：内存还归我们，得自己放掉。
        free(0, hGlobal);
        return false;
      }
      return true;
    } finally {
      close();
    }
  }
}

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Windows 桌面壁纸的**最小实现**：`user32!SystemParametersInfoW` 一次调用。
///
/// `SPI_SETDESKWALLPAPER(0x0014)` 把图片路径（UTF-16）交给系统即可 —— 系统
/// 会自己转码存一份副本（TranscodedWallpaper），原图放哪都行。标志位
/// `SPIF_UPDATEINIFILE | SPIF_SENDCHANGE (0x03)` 让改动立即生效并写进注册表。
///
/// 锁屏壁纸要走 WinRT（`Windows.System.UserProfile.LockScreen`），MVP 不做；
/// 多显示器样式沿用系统当前的壁纸适配方式，不去碰。
///
/// 不引第三方壁纸插件：这一条 FFI 调用就是全部，比引入一个只为它存在的
/// 包干净得多。
class WindowsWallpaper {
  WindowsWallpaper._();

  /// `SPI_SETDESKWALLPAPER` 与 `SPIF_UPDATEINIFILE | SPIF_SENDCHANGE`。
  static const _spiSetDesktopWallpaper = 0x0014;
  static const _spiFUpdateIniFile = 0x01;
  static const _spiFSendChange = 0x02;

  /// 测试注入口：接住参数，**不打真壁纸**。
  @visibleForTesting
  static int Function(int action, int uiParam, Pointer<Utf16> path, int flags)?
  systemParametersInfoW;

  static int _realSystemParametersInfoW(
    int action,
    int uiParam,
    Pointer<Utf16> path,
    int flags,
  ) {
    final user32 = DynamicLibrary.open('user32.dll');
    final spi =
        user32.lookupFunction<
              Uint32 Function(Uint32, Uint32, Pointer<Utf16>, Uint32),
              int Function(int, int, Pointer<Utf16>, int)
            >('SystemParametersInfoW');
    return spi(action, uiParam, path, flags);
  }

  /// 设桌面壁纸（主屏）。文件必须存在；任何异常都安静地返回 false。
  static Future<bool> setDesktopWallpaper(String imagePath) async {
    if (!Platform.isWindows) return false;
    try {
      if (!await File(imagePath).exists()) return false;
    } catch (_) {
      return false;
    }
    final Pointer<Utf16> pointer = imagePath.toNativeUtf16();
    try {
      final invoke = systemParametersInfoW ?? _realSystemParametersInfoW;
      final ok = invoke(
        _spiSetDesktopWallpaper,
        0,
        pointer,
        _spiFUpdateIniFile | _spiFSendChange,
      );
      return ok != 0;
    } catch (_) {
      return false;
    } finally {
      malloc.free(pointer);
    }
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/media/windows_wallpaper.dart';

/// SystemParametersInfoW 的参数封装测试。
///
/// 只打**假调用点**（`WindowsWallpaper.systemParametersInfoW`），绝不碰
/// 主人的真桌面壁纸 —— 真效果要当面验收，自动化只验参数对不对。
void main() {
  // Windows 之外的 CI 上这个封装直接 return false，参数断言没法做。
  if (!Platform.isWindows) return;

  tearDown(() => WindowsWallpaper.systemParametersInfoW = null);

  test('参数：action / flags / UTF-16 路径逐字节正确', () async {
    final dir = await Directory.systemTemp.createTemp('lc_wall');
    final file = File('${dir.path}/w.png');
    await file.writeAsBytes(Uint8List.fromList(const [1, 2, 3]));
    addTearDown(() => dir.delete(recursive: true));

    int? actionSeen;
    int? uiParamSeen;
    int? flagsSeen;
    String? pathSeen;
    WindowsWallpaper.systemParametersInfoW = (action, uiParam, path, flags) {
      actionSeen = action;
      uiParamSeen = uiParam;
      flagsSeen = flags;
      pathSeen = path.toDartString();
      return 1;
    };

    final ok = await WindowsWallpaper.setDesktopWallpaper(file.path);
    expect(ok, isTrue);
    expect(actionSeen, 0x0014, reason: 'SPI_SETDESKWALLPAPER');
    expect(uiParamSeen, 0);
    expect(flagsSeen, 0x03, reason: 'SPIF_UPDATEINIFILE | SPIF_SENDCHANGE');
    expect(pathSeen, file.path, reason: '路径要以 UTF-16 原样传给系统');
  });

  test('文件不存在：不调系统、返回 false', () async {
    var called = false;
    WindowsWallpaper.systemParametersInfoW = (_, _, _, _) {
      called = true;
      return 1;
    };
    final ok = await WindowsWallpaper.setDesktopWallpaper('Z:/no/such.png');
    expect(ok, isFalse);
    expect(called, isFalse, reason: '文件都不存在，不该去碰系统调用');
  });

  test('系统调用失败（返回 0）：安静地报 false', () async {
    final dir = await Directory.systemTemp.createTemp('lc_wall');
    final file = File('${dir.path}/w.png');
    await file.writeAsBytes(Uint8List.fromList(const [1]));
    addTearDown(() => dir.delete(recursive: true));
    WindowsWallpaper.systemParametersInfoW = (_, _, _, _) => 0;
    expect(await WindowsWallpaper.setDesktopWallpaper(file.path), isFalse);
  });

  test('malloc 分配的 UTF-16 内存在调用后要释放（能重复跑多次）', () async {
    final dir = await Directory.systemTemp.createTemp('lc_wall');
    final file = File('${dir.path}/w.png');
    await file.writeAsBytes(Uint8List.fromList(const [1]));
    addTearDown(() => dir.delete(recursive: true));
    WindowsWallpaper.systemParametersInfoW = (_, _, _, _) => 1;
    // 连跑多次：内存泄漏会让 drvier/CI 的 allocator 断言炸出来
    for (var i = 0; i < 5; i++) {
      expect(await WindowsWallpaper.setDesktopWallpaper(file.path), isTrue);
    }
  });
}

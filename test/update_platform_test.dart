import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/update/update_service.dart';

/// 检查更新的平台分派：Windows 版本号来源、固定资产名，
/// 以及「fallback 常量必须和 pubspec.yaml 同步」这条纪律。
void main() {
  test('Windows 版本号：走编译期常量，格式是 x.y.z + build', () async {
    final v = await UpdateService.appVersion();
    expect(v.versionName, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(v.versionCode, greaterThan(0));
  });

  test('Windows 下载资产名固定且不带版本号', () {
    if (!Platform.isWindows) return;
    expect(
      UpdateService.downloadAssetName,
      'lightcone-gallery-windows-x64.zip',
    );
  });

  test('版本常量与 pubspec.yaml 同步（不许再滞后）', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final line = pubspec.firstWhere((l) => l.startsWith('version:'));
    final version = line.split(':').last.trim();
    expect(version, UpdateService.appVersionFallback);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/ui/search_screen.dart';

/// 搜索框旁边的「以图搜图」外部入口（Pixez 同款位置）。
///
/// UI 入口本身是 IconButton + openUrl，逻辑极薄；widget 测试会因
/// `AppSettingsScope` 的 FFI 异步初始化在 fake-async 下挂住（实测），
/// 所以这里只守地址常量，按钮用真机/构建目视验收。
void main() {
  test('搜图站地址就是主人指定的那个', () {
    expect(
      kReverseImageSearchUrl,
      'https://fourevergreight.blogspot.com/p/image.html',
    );
  });
}

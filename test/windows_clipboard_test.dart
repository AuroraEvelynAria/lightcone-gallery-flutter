import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lightcone_flutter/media/windows_clipboard.dart';

/// 把 CF_HDROP 载荷解回路径列表，验证 buildDropFiles 的往返正确性。
List<String> decodeDropFiles(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final paths = <String>[];
  final current = <int>[];
  for (
    var offset = data.getUint32(0, Endian.little);
    offset + 2 <= bytes.length;
    offset += 2
  ) {
    final char = data.getUint16(offset, Endian.little);
    if (char == 0) {
      if (current.isEmpty) break; // 收尾的第二个 \0
      paths.add(String.fromCharCodes(current));
      current.clear();
    } else {
      current.add(char);
    }
  }
  return paths;
}

void main() {
  test('buildDropFiles：DROPFILES 头 + 双 null 结尾的 UTF-16 路径', () {
    final bytes = WindowsClipboard.buildDropFiles([r'C:\图\a.png']);
    final data = ByteData.sublistView(bytes);

    // pFiles=20（列表紧跟结构体）、fWide=TRUE；pt/fNC 保持全 0。
    expect(data.getUint32(0, Endian.little), 20);
    expect(data.getUint32(16, Endian.little), 1);
    // 一个路径：20 头 + (5 字符 + 各自 \0 + 收尾 \0) * 2 字节
    expect(bytes.length, 20 + (r'C:\图\a.png'.codeUnits.length + 2) * 2);
    expect(decodeDropFiles(bytes), [r'C:\图\a.png']);
  });

  test('buildDropFiles：多路径按传入顺序排列', () {
    final bytes = WindowsClipboard.buildDropFiles([r'D:\b.jpg', r'D:\a.png']);
    expect(decodeDropFiles(bytes), [r'D:\b.jpg', r'D:\a.png']);
  });

  test('copyFiles：过滤不存在的文件，只把存在的送进剪贴板', () async {
    final dir = Directory.systemTemp.createTempSync('lc-clip-');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    final a = File('${dir.path}${Platform.pathSeparator}a.png')
      ..writeAsStringSync('a');
    final b = File('${dir.path}${Platform.pathSeparator}b.png')
      ..writeAsStringSync('b');

    final captured = <Uint8List>[];
    WindowsClipboard.putHdrop = (bytes) {
      captured.add(bytes);
      return true;
    };
    addTearDown(() => WindowsClipboard.putHdrop = null);

    final ok = await WindowsClipboard.copyFiles([
      a.path,
      '${dir.path}${Platform.pathSeparator}missing.png',
      b.path,
    ]);
    expect(ok, isTrue);
    expect(captured, hasLength(1));
    expect(decodeDropFiles(captured.single), [a.path, b.path]);
  });

  test('copyFiles：一个真实文件都没有时返回 false 且不碰剪贴板', () async {
    var touched = false;
    WindowsClipboard.putHdrop = (_) => touched = true;
    addTearDown(() => WindowsClipboard.putHdrop = null);

    expect(await WindowsClipboard.copyFiles([]), isFalse);
    expect(
      await WindowsClipboard.copyFiles([r'Z:\definitely\not\here.png']),
      isFalse,
    );
    expect(touched, isFalse);
  });
}

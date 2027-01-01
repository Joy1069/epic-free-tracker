import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Web 端直接用内存字节调起浏览器分享（失败时由调用方降级为复制文案）。
Future<bool> sharePngBytes(Uint8List bytes, String fileName, String text) async {
  try {
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'image/png', name: fileName)],
      text: text,
    ));
    return true;
  } catch (_) {
    return false;
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// 把生成的分享卡片 PNG 写到临时目录并调起系统分享（Android / 桌面端）。
/// 返回 false 表示当前环境不支持或用户取消，由调用方决定降级提示。
Future<bool> sharePngBytes(Uint8List bytes, String fileName, String text) async {
  try {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$fileName');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'image/png')],
      text: text,
    ));
    return true;
  } catch (_) {
    return false;
  }
}

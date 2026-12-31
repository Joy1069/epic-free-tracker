import 'dart:convert';

import 'package:http/http.dart' as http;

import 'data.dart';

/// 通过 Steam 商店接口补全游戏详情：中文名、简介、截图、标签、评分、原价、配置要求。
/// Epic 侧只提供封面与限时信息；Steam 作为实时详情来源。
class SteamService {
  static const _search = 'https://store.steampowered.com/api/storesearch/';
  static const _detailsUrl = 'https://store.steampowered.com/api/appdetails';

  static const _dropName = {
    'soundtrack', 'ost', 'original soundtrack', 'dlc', 'art book',
    'artbook', 'dlc pack', 'season pass', 'upgrade', 'beta', 'demo',
  };

  static Future<GameInfo?> enrich(String title, String fallbackImg) async {
    final appid = await _findAppid(title);
    if (appid == null) return null;
    return _fetchDetails(appid, fallbackImg);
  }

  static Future<String?> _findAppid(String title) async {
    if (title.trim().isEmpty) return null;
    http.Response resp;
    try {
      resp = await http
          .get(Uri.parse('$_search?term=${Uri.encodeComponent(title)}&l=schinese&cc=cn'),
              headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      return null;
    }
    if (resp.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final items = (j['items'] as List? ?? []);
    String? firstApp;
    for (final raw in items) {
      if (raw is! Map) continue;
      final it = Map<String, dynamic>.from(raw);
      if (it['type'] != 'app') continue;
      final name = (it['name'] ?? '').toString();
      if (_isExcluded(name)) continue;
      final id = it['id']?.toString();
      if (id == null) continue;
      firstApp ??= id;
      if (_matches(title, name)) return id;
    }
    return firstApp;
  }

  static bool _isExcluded(String name) {
    final n = name.toLowerCase();
    return _dropName.any(n.contains);
  }

  static bool _matches(String a, String b) {
    final na = a.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5]'), '');
    final nb = b.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5]'), '');
    if (na.isEmpty || nb.isEmpty) return false;
    return nb.contains(na) || na.contains(nb);
  }

  static Future<GameInfo?> _fetchDetails(String appid, String fallbackImg) async {
    http.Response resp;
    try {
      resp = await http
          .get(Uri.parse('$_detailsUrl?appids=$appid&cc=cn&l=schinese'),
              headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      return null;
    }
    if (resp.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final node = j[appid];
    if (node is! Map || node['success'] != true) return null;
    final raw = node['data'];
    if (raw is! Map) return null;
    final a = Map<String, dynamic>.from(raw);

    String descOf(Object? e) => e is Map ? (e['description']?.toString() ?? '') : '';
    final tags = <String>[
      ...((a['genres'] as List? ?? []).map(descOf)),
      ...((a['categories'] as List? ?? []).map(descOf)),
    ].where((t) => t.isNotEmpty).toSet().toList();

    final media = <String>[
      if (a['header_image'] != null) a['header_image'].toString(),
      ...((a['screenshots'] as List? ?? [])
          .take(6)
          .map((e) => e is Map ? (e['path_full']?.toString() ?? '') : '')),
    ].where((u) => u.isNotEmpty).toList();
    if (media.isEmpty && fallbackImg.isNotEmpty) media.add(fallbackImg);

    final meta = a['metacritic'];
    final metaScore = meta is Map && meta['score'] != null
        ? int.tryParse(meta['score'].toString())
        : null;

    final price = a['price_overview'];
    final origPrice = price is Map && price['initial'] != null
        ? ((price['initial'] as num) / 100).round()
        : null;

    final req = a['pc_requirements'];
    final minReq = req is Map ? _parseReq(req['minimum']?.toString()) : null;
    final recReq = req is Map ? _parseReq(req['recommended']?.toString()) : null;

    return GameInfo(
      titleZh: a['name']?.toString(),
      media: media,
      intro: (a['short_description'] ?? '').toString(),
      tags: tags.take(4).toList(),
      opencritic: null, // OpenCritic 官方接口需密钥，暂不接入
      metacritic: metaScore,
      origPriceCNY: origPrice,
      steam: 'https://store.steampowered.com/app/$appid/',
      pros: const [],
      cons: const [],
      minReq: minReq,
      recReq: recReq,
    );
  }

  static PcReq? _parseReq(String? html) {
    if (html == null || html.isEmpty) return null;
    final text = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</(p|li|div|tr)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .trim();
    if (text.isEmpty) return null;

    // 中英文标签都要认：Steam 对独立游戏常直接返回英文 pc_requirements
    const table = <String, String>{
      'os': r'os|操作系统',
      'cpu': r'processor|cpu|处理器',
      'ram': r'memory|内存',
      'gpu': r'graphics|video card|显卡',
      'dx': r'directx',
      'disk': r'storage|hard drive|hard disk|存储空间',
    };
    final val = <String, String>{};
    for (final line in text.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      for (final e in table.entries) {
        if (val.containsKey(e.key)) continue;
        final re = RegExp('^(${e.value})\\s*\\*?\\s*[:：]', caseSensitive: false);
        if (re.hasMatch(t)) {
          val[e.key] = _afterColon(t);
          break;
        }
      }
    }

    final os = val['os'] ?? '';
    final cpu = val['cpu'] ?? '';
    final ram = val['ram'] ?? '';
    final gpu = val['gpu'] ?? '';
    final dx = val['dx'] ?? '';
    final disk = val['disk'] ?? '';
    if (cpu.isEmpty && gpu.isEmpty && ram.isEmpty && os.isEmpty && disk.isEmpty) return null;

    final ramMatch = RegExp(r'\d+').firstMatch(ram);
    final ramGb = ramMatch != null ? (int.tryParse(ramMatch.group(0)!) ?? 0) : 0;
    return PcReq(
      os: os.isEmpty ? 'Windows 10 64 位' : os,
      cpu: cpu.isEmpty ? '未标注' : cpu,
      ram: ramGb,
      gpu: gpu.isEmpty ? '未标注' : gpu,
      dx: dx.isEmpty ? null : dx,
      disk: disk.isEmpty ? null : disk,
    );
  }

  static String _afterColon(String line) {
    final idx = line.indexOf('：');
    final idx2 = line.indexOf(':');
    final i = idx >= 0 ? idx : idx2;
    return i >= 0 ? line.substring(i + 1).trim() : line.trim();
  }
}

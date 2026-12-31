// 构建期数据预计算脚本。
//
// 作用：把"运行时拿不到 / 很不稳定"的编辑类字段（媒体评分、Steam 好评率、
// 人工撰写的口碑关键词）提前算好，写进 assets/feed_enriched.json。
// App 打开时只读这个文件，不再实时抓这些字段。
//
// 用法（在工程根目录执行）：
//   dart run tool/enrich.dart
//
// 每周跑一次即可；跑完重新打包，新数据随包内置。
//
// 人工字段不会被覆盖：脚本会读取已有的 feed_enriched.json，
// 把其中的 "manual" 段（pros / cons / note）按游戏标题保留下来再写回。

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

const String _epicApi =
    'https://store-site-backend-static-ipv4.ak.epicgames.com/freeGamesPromotions'
    '?locale=zh-CN&country=CN&allowCountries=CN';
const String _steamSearch = 'https://store.steampowered.com/api/storesearch/';
const String _steamDetails = 'https://store.steampowered.com/api/appdetails';
const String _steamPage = 'https://store.steampowered.com/app';

const String _outPath = 'assets/feed_enriched.json';

const Set<String> _dropName = {
  'soundtrack', 'ost', 'original soundtrack', 'dlc', 'art book',
  'artbook', 'season pass', 'upgrade', 'beta', 'demo', 'bundle',
};

const Map<String, String> _ua = {
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36',
  'Accept-Language': 'zh-CN,zh;q=0.9',
};

class _Game {
  final String title;
  final String slug;
  final bool active;
  _Game(this.title, this.slug, this.active);
}

Future<String?> _get(String url, {bool json = false}) async {
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      final r = await http
          .get(Uri.parse(url), headers: json ? {..._ua, 'Accept': 'application/json'} : _ua)
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return utf8.decode(r.bodyBytes);
      stdout.writeln('    ! HTTP ${r.statusCode} $url');
    } catch (e) {
      stdout.writeln('    ! ${e.runtimeType} $url');
    }
    await Future.delayed(Duration(milliseconds: 600 * (attempt + 1)));
  }
  return null;
}

Future<List<_Game>> fetchEpicGames() async {
  final body = await _get(_epicApi, json: true);
  if (body == null) return [];
  final j = jsonDecode(body) as Map<String, dynamic>;
  final els = ((((j['data'] ?? {})['Catalog'] ?? {})['searchStore'] ?? {})['elements']) as List? ?? [];
  final now = DateTime.now();
  final out = <_Game>[];
  for (final raw in els) {
    if (raw is! Map) continue;
    final e = Map<String, dynamic>.from(raw);
    final title = '${e['title'] ?? ''}'.trim();
    if (title.isEmpty) continue;
    if (RegExp(r'^\s*mystery\s*game', caseSensitive: false).hasMatch(title)) continue;

    final slug = '${e['productSlug'] ?? e['urlSlug'] ?? ''}';
    final promos = (e['promotions'] ?? {}) as Map;

    bool active = false;
    for (final o in (promos['promotionalOffers'] as List? ?? [])) {
      for (final w in ((o as Map)['promotionalOffers'] as List? ?? [])) {
        final s = DateTime.tryParse('${(w as Map)['startDate'] ?? ''}');
        final en = DateTime.tryParse('${w['endDate'] ?? ''}');
        if (s != null && en != null && !now.isBefore(s) && now.isBefore(en)) active = true;
      }
    }
    bool upcoming = false;
    for (final o in (promos['upcomingPromotionalOffers'] as List? ?? [])) {
      for (final w in ((o as Map)['promotionalOffers'] as List? ?? [])) {
        final s = DateTime.tryParse('${(w as Map)['startDate'] ?? ''}');
        if (s != null && s.isAfter(now)) upcoming = true;
      }
    }
    if (!active && !upcoming) continue;
    out.add(_Game(title, slug, active));
  }
  return out;
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5]'), '');

bool _isExcluded(String name) {
  final n = name.toLowerCase();
  return _dropName.any(n.contains);
}

bool _titleMatches(String want, String got) {
  final a = _norm(want);
  final b = _norm(got);
  if (a.isEmpty || b.isEmpty) return false;
  return b.contains(a) || a.contains(b);
}

Future<String?> findAppid(String title) async {
  final body = await _get(
      '$_steamSearch?term=${Uri.encodeComponent(title)}&l=schinese&cc=cn',
      json: true);
  if (body == null) return null;
  final j = jsonDecode(body) as Map<String, dynamic>;
  String? firstApp;
  for (final raw in (j['items'] as List? ?? [])) {
    if (raw is! Map) continue;
    if (raw['type'] != 'app') continue;
    final name = '${raw['name'] ?? ''}';
    if (_isExcluded(name)) continue;
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) continue;
    firstApp ??= id;
    if (_titleMatches(title, name)) return id;
  }
  return firstApp;
}

/// 一台机器的配置要求（App 端 PcReq 的镜像）
class _Req {
  final String os, cpu, gpu;
  final int ram;
  final String? dx, disk;
  const _Req(this.os, this.cpu, this.ram, this.gpu, this.dx, this.disk);

  Map<String, dynamic> toJson() =>
      {'os': os, 'cpu': cpu, 'ram': ram, 'gpu': gpu, 'dx': dx, 'disk': disk};
}

/// 从 Steam 的 pc_requirements 文本里抠六个字段。
/// 中英文标签都认——独立游戏经常直接返回英文。
_Req? parseReq(String? html) {
  if (html == null || html.isEmpty) return null;
  final text = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|li|div|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
  if (text.isEmpty) return null;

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
      if (RegExp('^(${e.value})\\s*\\*?\\s*[:：]', caseSensitive: false).hasMatch(t)) {
        final i = t.indexOf('：') >= 0 ? t.indexOf('：') : t.indexOf(':');
        val[e.key] = i >= 0 ? t.substring(i + 1).trim() : t.trim();
        break;
      }
    }
  }
  if (!val.containsKey('cpu') && !val.containsKey('gpu') && !val.containsKey('os')) return null;

  final ramRaw = val['ram'] ?? '';
  final m = RegExp(r'\d+').firstMatch(ramRaw);
  return _Req(
    (val['os'] ?? '').isEmpty ? 'Windows 10 64 位' : val['os']!,
    (val['cpu'] ?? '').isEmpty ? '未标注' : val['cpu']!,
    m != null ? (int.tryParse(m.group(0)!) ?? 0) : 0,
    (val['gpu'] ?? '').isEmpty ? '未标注' : val['gpu']!,
    (val['dx'] ?? '').isEmpty ? null : val['dx'],
    (val['disk'] ?? '').isEmpty ? null : val['disk'],
  );
}

class _Details {
  final int? metacritic;
  final String? name;
  final _Req? minReq;
  final _Req? recReq;
  final List<String> media;
  const _Details(this.metacritic, this.name, this.minReq, this.recReq, this.media);
}

Future<_Details> fetchDetails(String appid) async {
  final body = await _get('$_steamDetails?appids=$appid&cc=cn&l=schinese', json: true);
  if (body == null) return const _Details(null, null, null, null, []);
  Map<String, dynamic> j;
  try {
    j = jsonDecode(body) as Map<String, dynamic>;
  } catch (_) {
    return const _Details(null, null, null, null, []);
  }
  final node = j[appid];
  if (node is! Map || node['success'] != true) {
    return const _Details(null, null, null, null, []);
  }
  final data = node['data'];
  if (data is! Map) return const _Details(null, null, null, null, []);

  final meta = data['metacritic'];
  final req = data['pc_requirements'];
  // 宣传图 + 前 6 张游戏截图：App 端实时抓不到 Steam 时也能用这份兜底展示
  final media = <String>[
    if (data['header_image'] != null) '${data['header_image']}',
    ...((data['screenshots'] as List? ?? const [])
        .take(6)
        .map((e) => e is Map ? '${e['path_full'] ?? ''}' : '')),
  ].where((u) => u.isNotEmpty).toSet().toList();
  return _Details(
    meta is Map ? int.tryParse('${meta['score'] ?? ''}') : null,
    '${data['name'] ?? ''}'.trim().isEmpty ? null : '${data['name']}'.trim(),
    req is Map ? parseReq(req['minimum']?.toString()) : null,
    req is Map ? parseReq(req['recommended']?.toString()) : null,
    media,
  );
}

/// 从商店页 HTML 抠出好评率。
/// 注意：Steam 对未登录请求会把「所有评测」替换成「你的语言」子集，
/// 因此这里如实记录口径（review_scope），不做成"全网好评率"。
class _Review {
  final int? pct;
  final String? desc;
  final int? count;
  final String? scope;
  const _Review(this.pct, this.desc, this.count, this.scope);
}

Future<_Review> fetchReview(String appid) async {
  final body = await _get('$_steamPage/$appid/?l=schinese&cc=cn');
  if (body == null) return const _Review(null, null, null, null);

  // 优先取「所有评测」那一行（未登录时 Steam 给的是简中口径）
  var seg = body;
  final anchor = body.indexOf('appReviewsAll_responsive');
  if (anchor > 0) seg = body.substring(anchor, (anchor + 1500).clamp(0, body.length));

  String? desc;
  final dm = RegExp(r'game_review_summary[^>]*>\s*([^<]+?)\s*<').firstMatch(seg) ??
      RegExp(r'game_review_summary[^>]*>\s*([^<]+?)\s*<').firstMatch(body);
  if (dm != null) desc = dm.group(1);

  int? pct;
  int? count;
  final pair = RegExp(r'\(([\d,]+)\s*篇中的\s*(\d+)%\)').firstMatch(seg) ??
      RegExp(r'([\d,]+)\s*篇用户评测中有\s*(\d+)%').firstMatch(body);
  if (pair != null) {
    count = int.tryParse(pair.group(1)!.replaceAll(',', ''));
    pct = int.tryParse(pair.group(2)!);
  }

  String? scope;
  final sm = RegExp(r'<span class="desc_short">([^<]+)</span>').firstMatch(seg);
  if (sm != null) scope = sm.group(1);

  return _Review(pct, desc, count, scope);
}

/// 保留上一次运行里人工写的字段（pros / cons / note）
Map<String, Map<String, dynamic>> loadManual() {
  final f = File(_outPath);
  if (!f.existsSync()) return {};
  try {
    final j = jsonDecode(f.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
    final out = <String, Map<String, dynamic>>{};
    for (final e in (j['games'] as List? ?? [])) {
      if (e is! Map) continue;
      final t = '${e['title'] ?? ''}';
      if (t.isEmpty) continue;
      final m = e['manual'];
      if (m is Map && m.isNotEmpty) out[t] = Map<String, dynamic>.from(m);
    }
    return out;
  } catch (_) {
    return {};
  }
}

/// 上一次运行写出的完整数据，用于「这次抓不到就保留旧值」
Map<String, Map<String, dynamic>> loadPrev() {
  final f = File(_outPath);
  if (!f.existsSync()) return {};
  try {
    final j = jsonDecode(f.readAsStringSync(encoding: utf8)) as Map<String, dynamic>;
    final out = <String, Map<String, dynamic>>{};
    for (final e in (j['games'] as List? ?? [])) {
      if (e is! Map) continue;
      final t = '${e['title'] ?? ''}';
      if (t.isNotEmpty) out[t] = Map<String, dynamic>.from(e);
    }
    return out;
  } catch (_) {
    return {};
  }
}

/// Steam 抓不到时沿用上次的旧值，避免一次运行把已有数据清空
Map<String, dynamic> keepOld(Map<String, dynamic> row, Map<String, dynamic>? old) {
  if (old == null) return row;
  const keys = [
    'title_zh', 'steam_appid', 'metacritic', 'review_pct',
    'review_desc', 'review_count', 'review_scope', 'min_req', 'rec_req',
  ];
  for (final k in keys) {
    if (row[k] == null && old[k] != null) row[k] = old[k];
  }
  // 图片列表：这次没抓到（空）就沿用上次的
  final m = row['media'];
  if ((m is! List || m.isEmpty) && old['media'] is List && (old['media'] as List).isNotEmpty) {
    row['media'] = old['media'];
  }
  return row;
}

Future<void> main(List<String> args) async {
  stdout.writeln('1/4 拉取 Epic 限免列表…');
  final games = await fetchEpicGames();
  stdout.writeln('    共 ${games.length} 款（含即将免费）');
  if (games.isEmpty) {
    stderr.writeln('Epic 列表为空，终止，避免把已有数据清空。');
    exitCode = 1;
    return;
  }

  final manual = loadManual();
  final prev = loadPrev();
  final rows = <Map<String, dynamic>>[];

  for (final g in games) {
    stdout.writeln('2/4 ${g.title}');
    final appid = await findAppid(g.title);
    if (appid == null) {
      stdout.writeln('    - Steam 未匹配到，跳过');
      rows.add(keepOld({
        'title': g.title,
        'epic_slug': g.slug,
        'active': g.active,
        'steam_appid': null,
        if (manual.containsKey(g.title)) 'manual': manual[g.title],
      }, prev[g.title]));
      continue;
    }
    stdout.writeln('    appid=$appid');

    final det = await fetchDetails(appid);
    await Future.delayed(const Duration(milliseconds: 400));

    stdout.writeln('3/4 读取商店页口碑…');
    final rv = await fetchReview(appid);
    await Future.delayed(const Duration(milliseconds: 400));

    final m = manual[g.title];
    final titleZh = (m?['title_zh'] as String?)?.trim().isNotEmpty == true
        ? (m!['title_zh'] as String)
        : det.name;
    final minReq = m?['min_req'] ?? det.minReq?.toJson();
    final recReq = m?['rec_req'] ?? det.recReq?.toJson();

    stdout.writeln('    中文名=${titleZh ?? '-'}  metacritic=${det.metacritic ?? '-'}  '
        '好评率=${rv.pct ?? '-'}%  ${rv.desc ?? ''}  ${rv.count ?? '-'} 篇  (${rv.scope ?? '-'})');
    stdout.writeln('    配置=${minReq != null ? '有最低' : '无最低'} / ${recReq != null ? '有推荐' : '无推荐'}');

    rows.add(keepOld({
      'title': g.title,
      'title_zh': titleZh,
      'epic_slug': g.slug,
      'active': g.active,
      'steam_appid': int.tryParse(appid),
      'metacritic': det.metacritic,
      'review_pct': rv.pct,
      'review_desc': rv.desc,
      'review_count': rv.count,
      'review_scope': rv.scope,
      'min_req': minReq,
      'rec_req': recReq,
      'media': det.media,
      if (manual.containsKey(g.title)) 'manual': manual[g.title],
    }, prev[g.title]));
  }

  final payload = {
    'generated_at': DateTime.now().toUtc().toIso8601String(),
    'source': 'Epic freeGamesPromotions + Steam storesearch/appdetails/storepage',
    'games': rows,
  };

  File(_outPath)
    ..createSync(recursive: true)
    ..writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(payload),
      encoding: utf8,
    );

  stdout.writeln('4/4 已写入 $_outPath');
  stdout.writeln('完成：${rows.length} 款，其中 ${rows.where((r) => r['metacritic'] != null).length} 款有媒体评分，'
      '${rows.where((r) => r['review_pct'] != null).length} 款有好评率。');
}
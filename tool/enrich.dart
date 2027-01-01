// 构建期数据预计算脚本。
//
// 作用：把"运行时拿不到 / 很不稳定"的编辑类字段（媒体评分、Steam 好评率、最近评测、
// 中文名、配置要求、图片）提前算好，写进 assets/feed_enriched.json，
// 同时复制一份到 docs/feed_enriched.json 供 GitHub Pages 镜像给 App 下载。
//
// 用法（在工程根目录执行）：
//   dart run tool/enrich.dart
//
// 人工字段不会被覆盖：脚本会读取已有的 feed_enriched.json，
// 把其中的 "manual" 段（pros / cons / note / title_zh / min_req / rec_req）按游戏标题保留下来再写回。

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

const String _epicApi =
    'https://store-site-backend-static-ipv4.ak.epicgames.com/freeGamesPromotions'
    '?locale=zh-CN&country=CN&allowCountries=CN';
const String _steamSearch = 'https://store.steampowered.com/api/storesearch/';
const String _steamDetails = 'https://store.steampowered.com/api/appdetails';
const String _steamPage = 'https://store.steampowered.com/app';
const String _ocSearch = 'https://api.opencritic.com/api/game/search';
const String _ocGame = 'https://api.opencritic.com/api/game';
const String _steamSpy = 'https://steamspy.com/api.php';
const String _steamCcu =
    'https://api.steampowered.com/ISteamUserStats/GetNumberOfCurrentPlayers/v1/';
const String _steamReviews = 'https://store.steampowered.com/appreviews';
const String _steamDeck = 'https://store.steampowered.com/saleaction/ajaxgetdeckappcompatibilityreport';

const String _outPath = 'assets/feed_enriched.json';
const String _docsPath = 'docs/feed_enriched.json';

/// 往期档案最多保留多少条
const int _maxHistory = 120;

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

class _SearchHit {
  final String appid;
  final String? name;
  const _SearchHit(this.appid, this.name);
}

Future<_SearchHit?> findAppid(String title) async {
  final body = await _get(
      '$_steamSearch?term=${Uri.encodeComponent(title)}&l=schinese&cc=cn',
      json: true);
  if (body == null) return null;
  Map<String, dynamic> j;
  try {
    j = jsonDecode(body) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
  _SearchHit? first;
  for (final raw in (j['items'] as List? ?? [])) {
    if (raw is! Map) continue;
    if (raw['type'] != 'app') continue;
    final name = '${raw['name'] ?? ''}'.trim();
    if (_isExcluded(name)) continue;
    final id = '${raw['id'] ?? ''}';
    if (id.isEmpty) continue;
    final hit = _SearchHit(id, name.isEmpty ? null : name);
    first ??= hit;
    if (_titleMatches(title, name)) return hit;
  }
  return first;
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
  final bool ok;
  final int? metacritic;
  final String? name;
  final _Req? minReq;
  final _Req? recReq;
  final List<String> media;
  final String? zhSupport;
  final List<String> features;
  final int? releaseYear;
  final bool? earlyAccess;
  final bool? hasDemo;
  final double? finalCny;
  final int? discountPct;
  final String intro;
  final List<String> tags;
  const _Details(
    this.ok,
    this.metacritic,
    this.name,
    this.minReq,
    this.recReq,
    this.media, {
    this.zhSupport,
    this.features = const [],
    this.releaseYear,
    this.earlyAccess,
    this.hasDemo,
    this.finalCny,
    this.discountPct,
    this.intro = '',
    this.tags = const [],
  });
}

const _Details _noDetails = _Details(false, null, null, null, null, []);

Future<_Details> fetchDetails(String appid) async {
  final body = await _get('$_steamDetails?appids=$appid&cc=cn&l=schinese', json: true);
  if (body == null) return _noDetails;
  Map<String, dynamic> j;
  try {
    j = jsonDecode(body) as Map<String, dynamic>;
  } catch (_) {
    return _noDetails;
  }
  final node = j[appid];
  if (node is! Map || node['success'] != true) return _noDetails;
  final data = node['data'];
  if (data is! Map) return _noDetails;

  final meta = data['metacritic'];
  final req = data['pc_requirements'];
  // 宣传图 + 前 6 张游戏截图：App 端实时抓不到 Steam 时也能用这份兜底展示
  final media = <String>[
    if (data['header_image'] != null) '${data['header_image']}',
    ...((data['screenshots'] as List? ?? const [])
        .take(6)
        .map((e) => e is Map ? '${e['path_full'] ?? ''}' : '')),
  ].where((u) => u.isNotEmpty).toSet().toList();
  // 中文支持：Steam 用 <strong>*</strong> 标注「具有完全音频支持的语言」
  String? zhSupport;
  final langs = '${data['supported_languages'] ?? ''}';
  if (langs.trim().isNotEmpty) {
    final lower = langs.toLowerCase();
    final hasZh = langs.contains('简体中文') ||
        langs.contains('繁体中文') ||
        lower.contains('simplified chinese') ||
        lower.contains('traditional chinese');
    if (!hasZh) {
      zhSupport = 'none';
    } else {
      final audioRe = RegExp(
          r'(简体中文|繁体中文|Simplified Chinese|Traditional Chinese)\s*(?:<strong>)?\*',
          caseSensitive: false);
      zhSupport = audioRe.hasMatch(langs) ? 'audio' : 'text';
    }
  }

  // 玩法 / 人数 / 手柄：用 Steam 分类 id，避免语言差异
  final catIds = <int>{};
  for (final c in (data['categories'] as List? ?? const [])) {
    if (c is Map) {
      final id = int.tryParse('${c['id']}');
      if (id != null) catIds.add(id);
    }
  }
  final features = <String>[];
  if (catIds.contains(2)) features.add('单人');
  if (catIds.contains(38)) {
    features.add('在线合作');
  } else if (catIds.contains(9)) {
    features.add('合作');
  }
  if (catIds.contains(39) || catIds.contains(24)) features.add('本地/同屏合作');
  if (catIds.contains(36)) {
    features.add('在线多人');
  } else if (catIds.contains(1)) {
    features.add('多人');
  }
  if (catIds.contains(28)) {
    features.add('手柄完全支持');
  } else if (catIds.contains(18)) {
    features.add('部分支持手柄');
  }

  // 类型标签 & 是否抢先体验
  final tags = <String>[];
  var early = false;
  for (final g in (data['genres'] as List? ?? const [])) {
    if (g is! Map) continue;
    final desc = '${g['description'] ?? ''}'.trim();
    if (desc.isNotEmpty) tags.add(desc);
    final gid = '${g['id'] ?? ''}';
    final dl = desc.toLowerCase();
    if (gid == '70' || dl.contains('early access') || desc.contains('抢先体验')) {
      early = true;
    }
  }

  int? releaseYear;
  final rel = data['release_date'];
  if (rel is Map) {
    final ym = RegExp(r'(19|20)\d{2}').firstMatch('${rel['date'] ?? ''}');
    if (ym != null) releaseYear = int.tryParse(ym.group(0)!);
  }

  // Steam appdetails 对没有 Demo 的游戏通常省略 demos 字段；仅按实际返回判断
  bool? hasDemo;
  if (data.containsKey('demos')) {
    hasDemo = data['demos'] is List && (data['demos'] as List).isNotEmpty;
  } else if ('${data['type'] ?? ''}' == 'game') {
    hasDemo = false;
  }

  double? finalCny;
  int? discountPct;
  final price = data['price_overview'];
  if (price is Map) {
    final fin = price['final'];
    if (fin is num) finalCny = double.parse((fin / 100).toStringAsFixed(2));
    final disc = price['discount_percent'];
    if (disc is num) discountPct = disc.toInt();
  }

  final intro = '${data['short_description'] ?? ''}'.trim();

  return _Details(
    true,
    meta is Map ? int.tryParse('${meta['score'] ?? ''}') : null,
    '${data['name'] ?? ''}'.trim().isEmpty ? null : '${data['name']}'.trim(),
    req is Map ? parseReq(req['minimum']?.toString()) : null,
    req is Map ? parseReq(req['recommended']?.toString()) : null,
    media,
    zhSupport: zhSupport,
    features: features,
    releaseYear: releaseYear,
    earlyAccess: early,
    hasDemo: hasDemo,
    finalCny: finalCny,
    discountPct: discountPct,
    intro: intro,
    tags: tags.take(4).toList(),
  );
}

/// 热度 / 时长 / Steam Deck 兼容等「锦上添花」的数据：任一失败都返回 null，不阻塞主流程
class _Stats {
  final int? ccu;
  final int? avgPlaytimeMin;
  final String? deck;
  const _Stats(this.ccu, this.avgPlaytimeMin, this.deck);
}


Future<Map<String, dynamic>?> _getJsonOnce(String url,
    {Map<String, String>? headers, int timeoutSec = 10}) async {
  try {
    final r = await http
        .get(Uri.parse(url), headers: {..._ua, ...?headers})
        .timeout(Duration(seconds: timeoutSec));
    if (r.statusCode != 200) return null;
    final decoded = jsonDecode(utf8.decode(r.bodyBytes));
    return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
  } catch (_) {
    return null;
  }
}

Future<int?> _fetchCcu(String appid) async {
  final j = await _getJsonOnce('$_steamCcu?appid=$appid&format=json', timeoutSec: 8);
  final resp = j?['response'];
  if (resp is Map && resp['player_count'] is num) {
    return (resp['player_count'] as num).toInt();
  }
  return null;
}

Future<int?> _fetchSteamSpyMinutes(String appid) async {
  final j = await _getJsonOnce('$_steamSpy?request=appdetails&appid=$appid', timeoutSec: 8);
  final avg = j?['average_forever'];
  if (avg is num && avg > 0) return avg.toInt();
  return null;
}

Future<int?> _fetchReviewPlaytimeMedian(String appid) async {
  final j = await _getJsonOnce(
    '$_steamReviews/$appid?json=1&num_per_page=100&language=all&purchase_type=all&filter=all',
    timeoutSec: 10,
    headers: {'Cookie': 'birthtime=283996801; wants_mature_content=1'},
  );
  final reviews = j?['reviews'];
  if (reviews is! List) return null;
  final mins = <int>[];
  for (final r in reviews) {
    if (r is! Map) continue;
    final a = r['author'];
    if (a is! Map) continue;
    final pt = a['playtime_forever'];
    if (pt is num && pt > 0) mins.add(pt.toInt());
  }
  if (mins.isEmpty) return null;
  mins.sort();
  return mins[mins.length ~/ 2];
}

Future<String?> _fetchDeckCompat(String appid) async {
  final j = await _getJsonOnce(
    '$_steamDeck?nAppID=$appid&l=schinese&cc=cn',
    timeoutSec: 8,
    headers: {'Referer': '$_steamPage/$appid/'},
  );
  if (j == null) return null;
  final tokens = <String>[];
  void walk(Object? v) {
    if (v is Map) {
      for (final e in v.entries) {
        if (e.key.toString().toLowerCase().contains('token') && e.value != null) {
          tokens.add('${e.value}'.toLowerCase());
        }
        walk(e.value);
      }
    } else if (v is List) {
      for (final e in v) {
        walk(e);
      }
    }
  }
  walk(j);
  final joined = tokens.join(' ');
  if (joined.contains('unsupported')) return 'unsupported';
  if (joined.contains('verified')) return 'verified';
  if (joined.contains('playable')) return 'playable';
  return null;
}

Future<_Stats> fetchStats(String appid) async {
  final ccu = await _fetchCcu(appid);
  await Future.delayed(const Duration(milliseconds: 150));
  final deck = await _fetchDeckCompat(appid);
  await Future.delayed(const Duration(milliseconds: 150));
  int? avg = await _fetchSteamSpyMinutes(appid);
  if (avg == null) {
    await Future.delayed(const Duration(milliseconds: 150));
    avg = await _fetchReviewPlaytimeMedian(appid);
  }
  return _Stats(ccu, avg, deck);
}

/// 从 Steam 好评 / 差评英文评测里提取高频实词，作为「好评焦点 / 差评焦点」前 3。
/// 拿不到评测（例如接口被限流）时返回空列表，不臆造关键词。
const Set<String> _stopWords = {
  'the', 'and', 'for', 'you', 'that', 'this', 'with', 'have', 'are', 'but', 'not',
  'was', 'they', 'all', 'can', 'just', 'get', 'like', 'one', 'out', 'even', 'still',
  'game', 'games', 'play', 'playing', 'played', 'really', 'very', 'much', 'more',
  'when', 'what', 'your', 'from', 'its', 'dont', 'cant', 'will', 'would', 'could',
  'should', 'about', 'there', 'their', 'then', 'than', 'them', 'been', 'being',
  'were', 'had', 'has', 'how', 'who', 'why', 'into', 'over', 'only', 'also', 'some',
  'any', 'because', 'after', 'before', 'does', 'did', 'doing', 'too', 'off', 'own',
  'same', 'such', 'once', 'here', 'each', 'both', 'few', 'most', 'other', 'which',
  'while', 'where', 'up', 'down', 'yes', 'so', 'if', 'or', 'on', 'in', 'to', 'of',
  'a', 'an', 'is', 'it', 'be', 'as', 'at', 'by', 'my', 'me', 'we', 'us', 'he', 'she',
  'him', 'her', 'his', 'do', 'make', 'makes', 'made', 'time', 'times', 'thing',
  'things', 'people', 'buy', 'buying', 'bought', 'worth', 'good', 'bad', 'great',
  'best', 'better', 'love', 'hate', 'fun', 'funny', 'new', 'old', 'day', 'days',
  'hours', 'hour', 'first', 'last', 'back', 'now', 'way', 'want', 'wants', 'wanted',
  'need', 'needs', 'know', 'think', 'see', 'look', 'looking', 'go', 'going', 'got',
  'give', 'given', 'take', 'takes', 'try', 'tried', 'trying', 'use', 'used', 'using',
  'work', 'works', 'working', 'well', 'right', 'sure', 'say', 'said', 'man',
  'lot', 'bit', 'two', 'three', 'every', 'never', 'always', 'again', 'around', 'through',
};

class _Keywords {
  final List<String> good;
  final List<String> bad;
  const _Keywords(this.good, this.bad);
}

const _Keywords _noKeywords = _Keywords([], []);

Future<List<String>> _topReviewWords(String appid, String type, String title) async {
  final j = await _getJsonOnce(
    '$_steamReviews/$appid?json=1&num_per_page=100&language=english&purchase_type=all&filter=all&review_type=$type',
    timeoutSec: 9,
    headers: {'Cookie': 'birthtime=283996801; wants_mature_content=1'},
  );
  final reviews = j?['reviews'];
  if (reviews is! List) return const [];
  final titleWords = title
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.length >= 3)
      .toSet();
  final counts = <String, int>{};
  for (final r in reviews) {
    if (r is! Map) continue;
    final text = '${r['review'] ?? ''}'.toLowerCase();
    for (final m in RegExp(r"[a-z][a-z'-]{2,}").allMatches(text)) {
      final w = m.group(0)!.replaceAll(RegExp(r"^['-]+|['-]+$"), '');
      if (w.length < 3 || _stopWords.contains(w) || titleWords.contains(w)) continue;
      counts[w] = (counts[w] ?? 0) + 1;
    }
  }
  if (counts.isEmpty) return const [];
  final list = counts.entries.where((e) => e.value >= 2).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (list.isEmpty) return const [];
  return list
      .take(3)
      .map((e) => e.key.isEmpty ? e.key : '${e.key[0].toUpperCase()}${e.key.substring(1)}')
      .toList();
}

Future<_Keywords> fetchReviewKeywords(String appid, String title) async {
  final bad = await _topReviewWords(appid, 'negative', title);
  if (bad.isEmpty) return _noKeywords;
  await Future.delayed(const Duration(milliseconds: 120));
  final good = await _topReviewWords(appid, 'positive', title);
  if (good.isEmpty) return _Keywords(const [], bad);
  return _Keywords(good, bad);
}

/// 从商店页 HTML 抠好评率。
/// 注意：Steam 对未登录请求会把「所有评测」替换成「你的语言」子集，
/// 因此这里如实记录口径（review_scope），不做成"全网好评率"。
class _Review {
  final int? pct;
  final String? desc;
  final int? count;
  final String? scope;
  const _Review(this.pct, this.desc, this.count, this.scope);
}

const _Review _noReview = _Review(null, null, null, null);

_Review _parseAllReview(String body) {
  // 优先取「所有评测」那一行（未登录时 Steam 给的是简中口径）
  var seg = body;
  final anchor = body.indexOf('appReviewsAll_responsive');
  if (anchor > 0) seg = body.substring(anchor, (anchor + 1800).clamp(0, body.length));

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

/// 最近 30 天评测摘要（商店页「最近评测」区块），拿不到就返回空
(int?, String?) _parseRecentReview(String body) {
  final anchor = body.indexOf('appReviewsRecent');
  if (anchor < 0) return (null, null);
  final seg = body.substring(anchor, (anchor + 1800).clamp(0, body.length));
  String? desc;
  final dm = RegExp(r'game_review_summary[^>]*>\s*([^<]+?)\s*<').firstMatch(seg);
  if (dm != null) desc = dm.group(1);
  int? pct;
  final pair = RegExp(r'\(([\d,]+)\s*篇中的\s*(\d+)%\)').firstMatch(seg) ??
      RegExp(r'([\d,]+)\s*篇用户评测中有\s*(\d+)%').firstMatch(seg) ??
      RegExp(r'(\d+)%').firstMatch(seg);
  if (pair != null) pct = int.tryParse(pair.group(pair.groupCount) ?? '');
  return (pct, desc);
}

String _jsonUnescape(String esc) {
  try {
    return jsonDecode('"$esc"') as String;
  } catch (_) {
    return esc;
  }
}

class _Page {
  final String? name;
  final _Req? minReq;
  final _Req? recReq;
  final _Review review;
  final int? recentPct;
  final String? recentDesc;
  const _Page(this.name, this.minReq, this.recReq, this.review, this.recentPct, this.recentDesc);
  static const empty = _Page(null, null, null, _noReview, null, null);
}

/// 一次请求商店页，同时解析：好评率、最近评测、中文名兜底、配置要求兜底
Future<_Page> fetchPage(String appid) async {
  final body = await _get('$_steamPage/$appid/?l=schinese&cc=cn');
  if (body == null) return _Page.empty;

  String? name;
  final nm = RegExp(r'id="appHubAppName"[^>]*>([^<]+)<').firstMatch(body);
  if (nm != null) {
    final s = nm.group(1)!.trim();
    if (s.isNotEmpty) name = s;
  }

  _Req? minReq;
  _Req? recReq;
  try {
    final reqRe = RegExp(
        r'"pc_requirements"\s*:\s*\{\s*"minimum"\s*:\s*"((?:[^"\\]|\\.)*)"(?:\s*,\s*"recommended"\s*:\s*"((?:[^"\\]|\\.)*)")?');
    final rm = reqRe.firstMatch(body);
    if (rm != null) {
      minReq = parseReq(_jsonUnescape(rm.group(1)!));
      final rec = rm.group(2);
      if (rec != null) recReq = parseReq(_jsonUnescape(rec));
    }
  } catch (_) {}

  final recent = _parseRecentReview(body);
  return _Page(name, minReq, recReq, _parseAllReview(body), recent.$1, recent.$2);
}

/// OpenCritic 没有公开免费 API，这里用网页端接口「尽力而为」：能用就记，不能用返回 null。
class _Oc {
  final int? score;
  final int? count;
  const _Oc(this.score, this.count);
}

Future<_Oc?> fetchOpenCritic(String title) async {
  try {
    final r1 = await http
        .get(
          Uri.parse('$_ocSearch?criteria=${Uri.encodeComponent(title)}'),
          headers: {..._ua, 'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 8));
    if (r1.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(r1.bodyBytes));
    final list = j is List ? j : (j is Map ? (j['results'] ?? j['games'] ?? const []) : const []);
    if (list is! List || list.isEmpty) return null;
    Map<String, dynamic>? best;
    for (final raw in list) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final n = '${m['name'] ?? ''}';
      if (best == null) best = m;
      if (_titleMatches(title, n)) {
        best = m;
        break;
      }
    }
    final id = best?['id'];
    if (id == null) return null;
    final r2 = await http
        .get(
          Uri.parse('$_ocGame/$id'),
          headers: {..._ua, 'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 8));
    if (r2.statusCode != 200) return null;
    final d = jsonDecode(utf8.decode(r2.bodyBytes));
    if (d is! Map) return null;
    final sc = d['topCriticScore'] ?? d['score'];
    final cnt = d['numReviews'] ?? d['reviewCount'];
    int? score;
    if (sc is num) score = sc.round();
    if (score == null || score <= 0) return null;
    return _Oc(score, cnt is num ? cnt.toInt() : int.tryParse('$cnt'));
  } catch (_) {
    return null;
  }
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

Map<String, dynamic> _loadPrevJson() {
  final f = File(_outPath);
  if (!f.existsSync()) return const {};
  try {
    final j = jsonDecode(f.readAsStringSync(encoding: utf8));
    if (j is Map<String, dynamic>) return j;
  } catch (_) {}
  return const {};
}

/// 上一次运行写出的完整数据，用于「这次抓不到就保留旧值」
Map<String, Map<String, dynamic>> loadPrev() {
  final prev = _loadPrevJson();
  final out = <String, Map<String, dynamic>>{};
  for (final e in (prev['games'] as List? ?? [])) {
    if (e is! Map) continue;
    final t = '${e['title'] ?? ''}';
    if (t.isNotEmpty) out[t] = Map<String, dynamic>.from(e);
  }
  return out;
}

/// Steam 抓不到时沿用上次的旧值，避免一次运行把已有数据清空
Map<String, dynamic> keepOld(Map<String, dynamic> row, Map<String, dynamic>? old) {
  if (old == null) return row;
  const keys = [
    'title_zh', 'steam_appid', 'metacritic', 'oc_score', 'oc_count',
    'review_pct', 'review_desc', 'review_count', 'review_scope',
    'recent_pct', 'recent_desc', 'min_req', 'rec_req',
    'zh_support', 'avg_playtime_min', 'has_demo', 'release_year', 'early_access',
    'deck', 'steam_final_cny', 'steam_discount_pct', 'intro',
  ];
  for (final k in keys) {
    if (row[k] == null && old[k] != null) row[k] = old[k];
  }
  // 列表字段：这次没抓到（空）就沿用上次的
  for (final k in const ['media', 'pros', 'cons', 'features', 'tags']) {
    final m = row[k];
    if ((m is! List || m.isEmpty) && old[k] is List && (old[k] as List).isNotEmpty) {
      row[k] = old[k];
    }
  }
  return row;
}

/// 把上一轮在领、这一轮已下架的游戏记进「往期」档案（新的在前）
List<Map<String, dynamic>> buildHistory(Map<String, dynamic> prevJson, List<Map<String, dynamic>> rows) {
  final currentTitles = rows.map((r) => '${r['title'] ?? ''}').toSet();
  final out = <Map<String, dynamic>>[];
  final seen = <String>{};
  void addFrom(Object? raw) {
    if (raw is! Map) return;
    final m = Map<String, dynamic>.from(raw);
    final t = '${m['title'] ?? ''}';
    if (t.isEmpty || seen.contains(t)) return;
    if (currentTitles.contains(t)) return;
    if (m['active'] == false) return;
    seen.add(t);
    out.add({
      'title': t,
      'title_zh': m['title_zh'],
      'steam_appid': m['steam_appid'],
      'metacritic': m['metacritic'],
      'review_pct': m['review_pct'],
      'review_desc': m['review_desc'],
    });
  }

  for (final r in (prevJson['games'] as List? ?? const [])) {
    addFrom(r);
  }
  for (final h in (prevJson['history'] as List? ?? const [])) {
    addFrom(h);
  }
  return out.take(_maxHistory).toList();
}

Future<void> main(List<String> args) async {
  stdout.writeln('1/5 拉取 Epic 限免列表…');
  final games = await fetchEpicGames();
  stdout.writeln('    共 ${games.length} 款（含即将免费）');
  if (games.isEmpty) {
    stderr.writeln('Epic 列表为空，终止，避免把已有数据清空。');
    exitCode = 1;
    return;
  }

  final manual = loadManual();
  final prevJson = _loadPrevJson();
  final prev = loadPrev();
  final rows = <Map<String, dynamic>>[];

  for (final g in games) {
    stdout.writeln('2/5 ${g.title}');
    final hit = await findAppid(g.title);
    if (hit == null) {
      stdout.writeln('    - Steam 未匹配到，跳过详情（标记待补全）');
      final row = keepOld({
        'title': g.title,
        'epic_slug': g.slug,
        'active': g.active,
        'steam_appid': null,
        if (manual.containsKey(g.title)) 'manual': manual[g.title],
      }, prev[g.title]);
      row['missing'] = row['steam_appid'] == null ? ['steam_match'] : <String>[];
      rows.add(row);
      continue;
    }
    final appid = hit.appid;
    stdout.writeln('    appid=$appid');

    final det = await fetchDetails(appid);
    await Future.delayed(const Duration(milliseconds: 400));

    stdout.writeln('3/5 读取商店页口碑…');
    final page = await fetchPage(appid);
    await Future.delayed(const Duration(milliseconds: 400));

    stdout.writeln('4/5 查询 OpenCritic（尽力而为）…');
    final oc = await fetchOpenCritic(g.title);
    await Future.delayed(const Duration(milliseconds: 250));

    stdout.writeln('    获取在线人数 / 平均时长 / Steam Deck 兼容 / 评测关键词（尽力而为）…');
    final stats = await fetchStats(appid);
    final keywords = await fetchReviewKeywords(appid, g.title);

    final m = manual[g.title];
    final manualPros = m?['pros'];
    final manualCons = m?['cons'];
    final titleZh = (m?['title_zh'] as String?)?.trim().isNotEmpty == true
        ? (m!['title_zh'] as String)
        : (det.name ?? hit.name ?? page.name);
    final minReq = m?['min_req'] ?? det.minReq?.toJson() ?? page.minReq?.toJson();
    final recReq = m?['rec_req'] ?? det.recReq?.toJson() ?? page.recReq?.toJson();

    final row = keepOld({
      'title': g.title,
      'title_zh': titleZh,
      'epic_slug': g.slug,
      'active': g.active,
      'steam_appid': int.tryParse(appid),
      'metacritic': det.metacritic,
      'oc_score': oc?.score,
      'oc_count': oc?.count,
      'review_pct': page.review.pct,
      'review_desc': page.review.desc,
      'review_count': page.review.count,
      'review_scope': page.review.scope,
      'recent_pct': page.recentPct,
      'recent_desc': page.recentDesc,
      'min_req': minReq,
      'rec_req': recReq,
      'media': det.media,
      'pros': manualPros is List ? manualPros : (keywords.good.isEmpty ? null : keywords.good),
      'cons': manualCons is List ? manualCons : (keywords.bad.isEmpty ? null : keywords.bad),
      'zh_support': det.zhSupport,
      'avg_playtime_min': stats.avgPlaytimeMin,
      'ccu': stats.ccu,
      'has_demo': det.hasDemo,
      'release_year': det.releaseYear,
      'early_access': det.earlyAccess,
      'features': det.features,
      'deck': stats.deck,
      'steam_final_cny': det.finalCny,
      'steam_discount_pct': det.discountPct,
      'intro': det.intro,
      'tags': det.tags,
      if (manual.containsKey(g.title)) 'manual': manual[g.title],
    }, prev[g.title]);

    // 抓取失败且没拿到旧值的字段记进 missing，App 端显示「资料补全中」而不是「官方未标注」
    final missing = <String>[];
    if (row['title_zh'] == null) missing.add('title_zh');
    if (!det.ok && row['min_req'] == null && row['rec_req'] == null) missing.add('details');
    if (row['review_pct'] == null) missing.add('review');
    if ((row['media'] as List?)?.isEmpty ?? true) missing.add('media');
    row['missing'] = missing;

    final mediaCount = (row['media'] as List?)?.length ?? 0;
    stdout.writeln('    中文名=${row['title_zh'] ?? '-'}  metacritic=${row['metacritic'] ?? '-'}  '
        'OC=${row['oc_score'] ?? '-'}  好评率=${row['review_pct'] ?? '-'}%  ${row['review_desc'] ?? ''}  '
        '${row['review_count'] ?? '-'} 篇 (${row['review_scope'] ?? '-'})  最近=${row['recent_pct'] ?? '-'}%  '
        '${row['recent_desc'] ?? ''}');
    stdout.writeln('    配置=${row['min_req'] != null ? '有最低' : '无最低'} / ${row['rec_req'] != null ? '有推荐' : '无推荐'}  '
        '图片=$mediaCount 张  缺失=${missing.isEmpty ? '无' : missing.join(',')}');
    stdout.writeln('    中文支持=${row['zh_support'] ?? '-'}  特征=${(row['features'] as List?)?.join('/') ?? '-'}  '
        '在线=${row['ccu'] ?? '-'}  均时长=${row['avg_playtime_min'] ?? '-'}min  '
        'Deck=${row['deck'] ?? '-'}  Demo=${row['has_demo'] ?? '-'}  '
        '发售=${row['release_year'] ?? '-'}${row['early_access'] == true ? ' 抢先体验' : ''}  '
        '差评焦点=${(row['cons'] as List?)?.join('/') ?? '-'}');

    rows.add(row);
  }

  final history = buildHistory(prevJson, rows);
  final payload = {
    'schema_version': 3,
    'generated_at': DateTime.now().toUtc().toIso8601String(),
    'source':
        'Epic freeGamesPromotions + Steam storesearch/appdetails/storepage/appreviews/在线人数 + SteamSpy + Steam Deck + OpenCritic(尽力而为)',
    'games': rows,
    'history': history,
  };

  const enc = JsonEncoder.withIndent('  ');
  File(_outPath)
    ..createSync(recursive: true)
    ..writeAsStringSync(enc.convert(payload), encoding: utf8);
  try {
    File(_docsPath)
      ..createSync(recursive: true)
      ..writeAsStringSync(enc.convert(payload), encoding: utf8);
  } catch (e) {
    stdout.writeln('    ! 写入 $_docsPath 失败：$e');
  }

  stdout.writeln('5/5 已写入 $_outPath');
  int missingGames = 0;
  for (final r in rows) {
    final miss = (r['missing'] as List?) ?? const [];
    if (miss.isNotEmpty) missingGames++;
  }
  stdout.writeln('完成：${rows.length} 款（其中 $missingGames 款有字段待补全），往期档案 ${history.length} 条，'
      '${rows.where((r) => r['metacritic'] != null).length} 款有媒体评分，'
      '${rows.where((r) => r['review_pct'] != null).length} 款有好评率。');
}

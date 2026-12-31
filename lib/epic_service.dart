import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

class FreeGame {
  final String title;
  final DateTime? start;
  final DateTime? end;
  final String img;
  final List<String> images;
  final String url;
  final bool mystery;
  final bool upcoming;
  const FreeGame({
    required this.title,
    this.start,
    this.end,
    this.img = '',
    this.images = const [],
    this.url = '',
    this.mystery = false,
    this.upcoming = false,
  });
}

class FreeFeed {
  final List<FreeGame> games;
  final FreeGame? next;
  final bool live;
  const FreeFeed({this.games = const [], this.next, this.live = false});
}

/// Epic feed 里可用的图片类型，按展示优先级排列
const List<String> _imgOrder = [
  'OfferImageWide',
  'DieselStoreFrontWide',
  'OfferImageTall',
  'Thumbnail',
];

List<FreeGame> _parse(Map<String, dynamic> json) {
  final now = DateTime.now();
  final els = (((json['data'] ?? {})['Catalog'] ?? {})['searchStore'] ?? {})['elements'];
  final out = <FreeGame>[];
  if (els is! List) return out;
  for (final raw in els) {
    if (raw is! Map) continue;
    final e = Map<String, dynamic>.from(raw);
    final promos = (e['promotions'] ?? {}) as Map;
    final upcomingPromos = (promos['upcomingPromotionalOffers'] ?? []) as List;
    final cur = <Map<String, dynamic>>[];
    for (final o in (promos['promotionalOffers'] ?? []) as List) {
      for (final w in (o['promotionalOffers'] ?? []) as List) {
        cur.add(Map<String, dynamic>.from(w as Map));
      }
    }
    final up = <Map<String, dynamic>>[];
    for (final o in upcomingPromos) {
      for (final w in ((o as Map)['promotionalOffers'] ?? []) as List) {
        up.add(Map<String, dynamic>.from(w as Map));
      }
    }
    DateTime? dt(dynamic v) => v is String ? DateTime.tryParse(v) : null;
    Map<String, dynamic>? curWin;
    for (final w in cur) {
      final s = dt(w['startDate']);
      final en = dt(w['endDate']);
      if (s != null && en != null && !now.isBefore(s) && now.isBefore(en)) {
        curWin = w;
        break;
      }
    }
    // 零点刚过时 Epic 后端偶尔还没把已开始的档期从 upcoming 挪到 current：
    // 把「开始时间已到且尚未结束」的 upcoming 档期也视作当前可领，避免换新瞬间漏掉新游戏。
    if (curWin == null) {
      for (final w in up) {
        final s = dt(w['startDate']);
        final en = dt(w['endDate']);
        if (s != null && en != null && !now.isBefore(s) && now.isBefore(en)) {
          curWin = w;
          break;
        }
      }
    }
    Map<String, dynamic>? upWin;
    for (final w in up) {
      final s = dt(w['startDate']);
      if (s != null && s.isAfter(now)) {
        if (upWin == null || s.isBefore(dt(upWin['startDate'])!)) upWin = w;
      }
    }
    if (curWin == null && upWin == null) continue;

    // Epic 自带多张图：宽图 / 商店宽图 / 竖图 / 缩略图，按优先级收集去重
    final picked = <String, String>{};
    for (final i in (e['keyImages'] ?? []) as List) {
      if (i is! Map) continue;
      final t = '${i['type'] ?? ''}';
      final u = '${i['url'] ?? ''}';
      if (u.isEmpty || !_imgOrder.contains(t)) continue;
      picked[t] = u;
    }
    final images = <String>[];
    for (final t in _imgOrder) {
      final u = picked[t];
      // DieselStoreFrontWide 常与 OfferImageWide 同一张图，按 URL 再去一次重
      if (u != null && u.isNotEmpty && !images.contains(u)) images.add(u);
    }
    final img = images.isNotEmpty ? images.first : '';
    final slug = (e['productSlug'] ?? e['urlSlug'] ?? '') as String;
    final title = (e['title'] ?? '') as String;
    out.add(FreeGame(
      title: title,
      start: dt((curWin ?? upWin)!['startDate']),
      end: dt((curWin ?? upWin)!['endDate']),
      img: img,
      images: images,
      url: 'https://store.epicgames.com/zh-CN/p/$slug',
      mystery: RegExp(r'^\s*mystery\s*game', caseSensitive: false).hasMatch(title),
      upcoming: curWin == null,
    ));
  }
  return out;
}

/// 首页展示规则：
/// 1) 两款同时可领 → 都显示
/// 2) 只有一款可领 + 下一款未知 → 只显示这一款 + 底部「下一款」提示
/// 3) 只有一款可领 + 下一款已知 → 显示这一款 + 下一款
FreeFeed _buildFeed(List<FreeGame> all, bool live) {
  final active = all.where((g) => !g.upcoming).take(2).toList();
  final upNext = all.where((g) => g.upcoming).toList()
    ..sort((a, b) => (a.start ?? DateTime(2100)).compareTo(b.start ?? DateTime(2100)));
  final next = upNext.isEmpty ? null : upNext.first;
  if (active.length >= 2) return FreeFeed(games: active, live: live);
  if (active.length == 1 && next != null && !next.mystery) {
    return FreeFeed(games: [active.first, next], live: live);
  }
  return FreeFeed(games: active, next: next, live: live);
}

FreeFeed feedFromSnapshot() {
  try {
    final json = jsonDecode(kSnapshotJson) as Map<String, dynamic>;
    return _buildFeed(_parse(json), false);
  } catch (_) {
    return const FreeFeed();
  }
}

Future<FreeFeed> fetchFeed() async {
  http.Response? resp;
  Object? lastErr;
  // 首次请求偶发超时/断网，自动重试一次
  for (var attempt = 0; attempt < 2; attempt++) {
    try {
      resp = await http
          .get(Uri.parse(kEpicApi), headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) break;
      lastErr = Exception('HTTP ${resp.statusCode}');
    } catch (e) {
      lastErr = e;
    }
    if (attempt == 0) await Future.delayed(const Duration(seconds: 2));
  }
  if (resp == null) throw lastErr ?? Exception('network unavailable');
  if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
  final json = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
  return _buildFeed(_parse(json), true);
}

// ---- 最近一次成功数据的本地缓存：冷启动 / 接口失败时兜底展示，避免空态 ----

const String _kFeedKey = 'efn_feed_cache';

Map<String, dynamic> _gToJson(FreeGame g) => {
      'title': g.title,
      'start': g.start?.toUtc().toIso8601String(),
      'end': g.end?.toUtc().toIso8601String(),
      'img': g.img,
      'images': g.images,
      'url': g.url,
      'mystery': g.mystery,
      'upcoming': g.upcoming,
    };

FreeGame _gFromJson(Map<String, dynamic> j) => FreeGame(
      title: (j['title'] ?? '') as String,
      start: DateTime.tryParse((j['start'] ?? '') as String? ?? ''),
      end: DateTime.tryParse((j['end'] ?? '') as String? ?? ''),
      img: (j['img'] ?? '') as String,
      images: ((j['images'] as List?) ?? const [])
          .map((e) => '$e')
          .where((e) => e.isNotEmpty)
          .toList(),
      url: (j['url'] ?? '') as String,
      mystery: (j['mystery'] ?? false) as bool,
      upcoming: (j['upcoming'] ?? false) as bool,
    );

Future<FreeFeed> loadCachedFeed() async {
  try {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_kFeedKey);
    if (raw == null) return const FreeFeed();
    final j = jsonDecode(raw) as Map<String, dynamic>;
    final games = ((j['games'] as List? ?? [])
            .map((e) => _gFromJson(Map<String, dynamic>.from(e as Map)))
            .toList());
    final next = j['next'] == null
        ? null
        : _gFromJson(Map<String, dynamic>.from(j['next'] as Map));
    return FreeFeed(games: games, next: next, live: j['live'] ?? false);
  } catch (_) {
    return const FreeFeed();
  }
}

Future<void> saveCachedFeed(FreeFeed f) async {
  try {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(
      _kFeedKey,
      jsonEncode({
        'games': f.games.map(_gToJson).toList(),
        'next': f.next == null ? null : _gToJson(f.next!),
        'live': f.live,
      }),
    );
  } catch (_) {}
}

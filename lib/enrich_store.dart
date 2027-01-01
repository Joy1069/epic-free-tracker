import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

/// 远程预计算数据的候选地址（按顺序尝试，任一成功即可）。
/// 仓库已设为公开，手机上无需登录即可下载：
/// 1) raw.githubusercontent 主源
/// 2) GitHub Pages 镜像（Fastly CDN，若已开启 Pages 则可用）
/// 3) jsDelivr 镜像（@main 分支有缓存延迟，仅作最后兜底）
const List<String> kEnrichRemoteUrls = [
  'https://raw.githubusercontent.com/Joy1069/epic-free-tracker/main/assets/feed_enriched.json',
  'https://joy1069.github.io/epic-free-tracker/feed_enriched.json',
  'https://cdn.jsdelivr.net/gh/Joy1069/epic-free-tracker@main/assets/feed_enriched.json',
];

const String _kCacheKey = 'enrich_cache_v1';

/// 构建期预计算的数据（由 tool/enrich.dart 生成 assets/feed_enriched.json）。
///
/// 目的：把评分、好评率、口碑关键词这类"运行时拿不到或很脆弱"的字段提前算好，
/// App 打开时只读不算，网络失败也不影响这些内容。
/// 每天由 GitHub Actions 更新到仓库；App 打开时静默拉一次远程最新 JSON，
/// 比内置/缓存的新就替换并缓存到本地。
class EnrichEntry {
  final String title;
  final int? steamAppid;
  final int? metacritic;
  final int? ocScore;
  final int? reviewPct;
  final String? reviewDesc;
  final int? reviewCount;
  final String? reviewScope;
  final int? recentPct;
  final String? recentDesc;
  final String? titleZh;
  final PcReq? minReq;
  final PcReq? recReq;
  final List<String> pros;
  final List<String> cons;
  final List<String> media;

  // —— schema v3 决策辅助字段（均为可选，旧数据缺失时自动隐藏对应标签）——
  /// 中文支持：audio 中文语音 / text 仅界面字幕 / none 无中文 / null 未知
  final String? zhSupport;

  /// 评测玩家平均游戏时长（分钟，构建期尽力而为）
  final int? avgPlaytimeMin;

  /// 构建期统计的 Steam 当前在线人数
  final int? ccu;

  /// 是否有试玩版 Demo
  final bool? hasDemo;

  /// 发售年份
  final int? releaseYear;

  /// 是否抢先体验
  final bool? earlyAccess;

  /// 玩法/操作特征：单人、在线合作、多人、手柄支持等
  final List<String> features;

  /// Steam Deck 兼容：verified / playable / unsupported / null 未知
  final String? deck;

  /// Steam 当前售价（人民币元）与折扣百分比
  final double? steamFinalCny;
  final int? steamDiscountPct;

  /// 构建期缓存的一句话简介与类型标签（实时抓取失败时兜底）
  final String intro;
  final List<String> tags;

  /// 构建期抓取失败、之后会自动重试补全的字段（如 steam_match / details / review / title_zh）
  final List<String> missing;

  const EnrichEntry({
    required this.title,
    this.steamAppid,
    this.metacritic,
    this.ocScore,
    this.reviewPct,
    this.reviewDesc,
    this.reviewCount,
    this.reviewScope,
    this.recentPct,
    this.recentDesc,
    this.titleZh,
    this.minReq,
    this.recReq,
    this.pros = const [],
    this.cons = const [],
    this.media = const [],
    this.zhSupport,
    this.avgPlaytimeMin,
    this.ccu,
    this.hasDemo,
    this.releaseYear,
    this.earlyAccess,
    this.features = const [],
    this.deck,
    this.steamFinalCny,
    this.steamDiscountPct,
    this.intro = '',
    this.tags = const [],
    this.missing = const [],
  });

  factory EnrichEntry.fromJson(Map<String, dynamic> j) {
    int? asInt(Object? v) {
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v.trim());
      return null;
    }

    List<String> asList(Object? v) {
      if (v is! List) return const [];
      return v.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
    }

    String? asStr(Object? v) {
      if (v == null) return null;
      final s = '$v'.trim();
      return s.isEmpty ? null : s;
    }

    bool? asBool(Object? v) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      if (v is String) {
        final t = v.trim().toLowerCase();
        if (t == 'true' || t == '1') return true;
        if (t == 'false' || t == '0') return false;
      }
      return null;
    }

    double? asDouble(Object? v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v.trim());
      return null;
    }

    return EnrichEntry(
      title: '${j['title'] ?? ''}'.trim(),
      steamAppid: asInt(j['steam_appid']),
      metacritic: asInt(j['metacritic']),
      ocScore: asInt(j['oc_score']),
      reviewPct: asInt(j['review_pct']),
      reviewDesc: asStr(j['review_desc']),
      reviewCount: asInt(j['review_count']),
      reviewScope: asStr(j['review_scope']),
      recentPct: asInt(j['recent_pct']),
      recentDesc: asStr(j['recent_desc']),
      titleZh: asStr(j['title_zh']),
      minReq: PcReq.fromJson(j['min_req']),
      recReq: PcReq.fromJson(j['rec_req']),
      pros: asList(j['pros']),
      cons: asList(j['cons']),
      media: asList(j['media']),
      zhSupport: asStr(j['zh_support']),
      avgPlaytimeMin: asInt(j['avg_playtime_min']),
      ccu: asInt(j['ccu']),
      hasDemo: asBool(j['has_demo']),
      releaseYear: asInt(j['release_year']),
      earlyAccess: asBool(j['early_access']),
      features: asList(j['features']),
      deck: asStr(j['deck']),
      steamFinalCny: asDouble(j['steam_final_cny']),
      steamDiscountPct: asInt(j['steam_discount_pct']),
      intro: asStr(j['intro']) ?? '',
      tags: asList(j['tags']),
      missing: asList(j['missing']),
    );
  }

  /// 配置要求是否属于「源站抓取失败、之后会自动补全」而非「官方确实没写」
  bool get configPending => missing.contains('details') || missing.contains('steam_match');
}

/// 往期喜加一档案里的一条记录
class HistoryEntry {
  final String title;
  final String? titleZh;
  final int? steamAppid;
  final int? metacritic;
  final int? reviewPct;
  final String? reviewDesc;

  const HistoryEntry({
    required this.title,
    this.titleZh,
    this.steamAppid,
    this.metacritic,
    this.reviewPct,
    this.reviewDesc,
  });

  factory HistoryEntry.fromJson(Map<String, dynamic> j) {
    int? asInt(Object? v) {
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v.trim());
      return null;
    }

    String? asStr(Object? v) {
      if (v == null) return null;
      final s = '$v'.trim();
      return s.isEmpty ? null : s;
    }

    return HistoryEntry(
      title: '${j['title'] ?? ''}'.trim(),
      titleZh: asStr(j['title_zh']),
      steamAppid: asInt(j['steam_appid']),
      metacritic: asInt(j['metacritic']),
      reviewPct: asInt(j['review_pct']),
      reviewDesc: asStr(j['review_desc']),
    );
  }
}

class EnrichStore {
  final Map<String, EnrichEntry> _byTitle;
  final String generatedAt;
  final List<HistoryEntry> history;

  EnrichStore(this._byTitle, this.generatedAt, {this.history = const []});

  EnrichStore.empty() : _byTitle = const {}, generatedAt = '', history = const [];

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u4e00-\u9fa5]'), '');

  static DateTime _stamp(String s) =>
      DateTime.tryParse(s) ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// 判断 a 的数据是否比 b 新（用于远程/缓存/内置三者取最新）
  static bool isAfter(String a, String b) => _stamp(a).isAfter(_stamp(b));

  /// 把一段 JSON 文本解析成 EnrichStore；格式不对或没有游戏时返回 null。
  static EnrichStore? parse(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final list = j['games'];
      final map = <String, EnrichEntry>{};
      if (list is List) {
        for (final e in list) {
          if (e is! Map) continue;
          final entry = EnrichEntry.fromJson(Map<String, dynamic>.from(e));
          if (entry.title.isEmpty) continue;
          map[_norm(entry.title)] = entry;
        }
      }
      if (map.isEmpty) return null;
      final hist = <HistoryEntry>[];
      final rawHist = j['history'];
      if (rawHist is List) {
        for (final e in rawHist) {
          if (e is! Map) continue;
          final h = HistoryEntry.fromJson(Map<String, dynamic>.from(e));
          if (h.title.isNotEmpty) hist.add(h);
        }
      }
      return EnrichStore(map, '${j['generated_at'] ?? ''}', history: hist);
    } catch (_) {
      return null;
    }
  }

  /// 先读包内数据，再读上次缓存的远程数据；谁新用谁。
  /// 读不到资源（例如旧包、文件被删）时返回空表，界面自动隐藏对应行。
  static Future<EnrichStore> load() async {
    EnrichStore? bundled;
    try {
      bundled = parse(await rootBundle.loadString('assets/feed_enriched.json'));
    } catch (_) {}

    EnrichStore? cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCacheKey);
      if (raw != null && raw.isNotEmpty) cached = parse(raw);
    } catch (_) {}

    if (cached != null && (bundled == null || isAfter(cached.generatedAt, bundled.generatedAt))) {
      return cached;
    }
    return bundled ?? EnrichStore.empty();
  }

  /// 打开 App 时静默拉一次远程最新数据：
  /// 比当前（内置或缓存）新就写入本地缓存并返回新数据；没有更新或全部地址失败返回 null。
  Future<EnrichStore?> checkUpdate() async {
    for (final url in kEnrichRemoteUrls) {
      try {
        final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 6));
        if (r.statusCode != 200) continue;
        final body = utf8.decode(r.bodyBytes);
        final fresh = parse(body);
        if (fresh == null) continue;
        // 能访问的地址返回的是同一份数据：不比当前新就不用再看下一个地址了
        if (!isAfter(fresh.generatedAt, generatedAt)) return null;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kCacheKey, body);
        } catch (_) {}
        return fresh;
      } catch (_) {
        // 该地址不通，换下一个
      }
    }
    return null;
  }

  EnrichEntry? forTitle(String title) => _byTitle[_norm(title)];
}
